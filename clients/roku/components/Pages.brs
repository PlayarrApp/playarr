' Pages.brs
'
' The web "page shell" screens on Roku: Watchlist, Requests, Release Calendar and Preferences (Settings). They share
' one builder: a header (round back button, title, the shell clock), an optional right-hand content panel and a list of
' focusable controls moved with the D-pad. Geometry, sizes, weights and colours come from the web DOM at 1920x1080
' (scripts/parity/capture-web.mjs --dump-dom). Colours are theme roles (Theme.brs), never literals.

sub pagesInit()
    browseChromeInit()
    edgeFadesInit()
    m.pageGroup = m.top.findNode("pageGroup")
    m.pageBg = m.top.findNode("pageBg")
    m.pageHead = m.top.findNode("pageHead")
    m.pageBody = m.top.findNode("pageBody")
    m.pageRing = m.top.findNode("pageRing")
    m.pagePanel = m.top.findNode("pagePanel")
    m.pagePanelFade = m.top.findNode("pagePanelFade")
    m.pagePanelTint = m.top.findNode("pagePanelTint")
    m.clientsStageBg = m.top.findNode("clientsStageBg")
    m.clientsStageChrome = m.top.findNode("clientsStageChrome")
    m.clientsStageLogo = m.top.findNode("clientsStageLogo")
    m.clientsThemePill = m.top.findNode("clientsThemePill")
    m.clientsThemeIcon = m.top.findNode("clientsThemeIcon")
    m.clientsThemeLabel = m.top.findNode("clientsThemeLabel")
    m.clientsThemeChevron = m.top.findNode("clientsThemeChevron")
    m.clientsLangPill = m.top.findNode("clientsLangPill")
    m.clientsLangIcon = m.top.findNode("clientsLangIcon")
    m.clientsLangLabel = m.top.findNode("clientsLangLabel")
    m.clientsLangChevron = m.top.findNode("clientsLangChevron")
    m.clientBubbles = []
    ThemeSetRole(m.pagePanel, "surface")
    ThemeSetRole(m.pagePanelTint, "panel")
    ThemeSetRole(m.pagePanelFade, "panel")
    ThemeSetRole(m.pageRing, "focusRing")
    m.pageItems = []
    m.pageFocusIdx = 0
    m.pageKind = ""
    m.clientGuideOpen = false
    m.clientActiveId = ""
    m.clientsScrollBottom = 0
    m.pageData = invalid
    m.pageStatus = ""
    m.calendarAnchor = invalid
    m.calendarView = "month"
    m.calendarViewDialogPendingClose = false
    m.calendarKinds = []
    m.calFilterTypes = {}
    m.calFilterStatuses = {}
    m.calFilterMonitored = false
    m.calFiltersOpen = false
    m.pageScrollY = 0
    m.settingsPanel = "appearance"
    m.artworkSizePref = "medium"
    m.calendarArtPosters = []
    m.calendarArtPosterIndex = 0
    m.calendarArtVisibleSlots = {}
    m.calendarArtHasArt = false
    m.calendarArtPosterOverflow = false
end sub

' ---------------------------------------------------------------------------
' Builders

function pgLabel(parent as Object, x as Float, y as Float, w as Float, h as Float, text as String, size as Float, weight as Integer, role as String, opts = invalid as Dynamic) as Object
    label = CreateObject("roSGNode", "WebLabel")
    label.translation = [x, y]
    label.setFields({ size: size, weight: weight, height: h })
    if w > 0 then label.width = w
    label.color = ThemeColor(role)
    ThemeSetRole(label, role)
    if opts <> invalid
        if opts.horizAlign <> invalid then label.horizAlign = opts.horizAlign
        if opts.vertAlign <> invalid then label.vertAlign = opts.vertAlign
        if opts.wrap = true
            label.wrap = true
            ' Web lines are about 1.45 em apart.
            label.lineHeight = size * 1.45
        end if
        if opts.maxLines <> invalid then label.maxLines = opts.maxLines
        if opts.lineSpacing <> invalid then label.lineSpacing = opts.lineSpacing
        if opts.mono = true then label.tracking = 0
        if opts.tracking <> invalid then label.tracking = opts.tracking
        if opts.aria <> invalid then label.aria = opts.aria
        if opts.radius <> invalid then label.radius = opts.radius
    end if
    label.text = text
    parent.AppendChild(label)
    return label
end function

function pgTrackedText(parent as Object, x as Float, y as Float, w as Float, text as String, size as Float, weight as Integer, tracking as Float, role as String, upper = false as Boolean, horizAlign = "left" as String, maxLines = 1 as Integer, lineHeight = 0.0 as Float, aria = "" as String) as Object
    label = CreateObject("roSGNode", "TrackedText")
    label.translation = [x, y]
    spec = { text: text, size: size, weight: weight, tracking: tracking, role: role, upper: upper }
    if aria <> "" then spec.aria = aria
    if w > 0
        spec.width = w
        spec.horizAlign = horizAlign
        spec.maxLines = maxLines
        spec.lineHeight = lineHeight
    end if
    label.spec = spec
    parent.AppendChild(label)
    return label
end function

function pgRect(parent as Object, x as Float, y as Float, w as Float, h as Float, role as String, alpha = -1 as Integer) as Object
    rect = CreateObject("roSGNode", "Rectangle")
    rect.translation = [x, y]
    rect.width = w
    rect.height = h
    rect.color = ThemeColor(role, alpha)
    ThemeSetRole(rect, role, alpha)
    parent.AppendChild(rect)
    return rect
end function

function pgRadiusFor(h as Float, r as Float) as Integer
    if r >= 82 then return 82
    if r = 29 and h >= 56 and h <= 60 then return 29
    if r >= 25 then return 25
    if r = 14 then return 14
    if r >= 12 then return 12
    return 6
end function

' Rounded rectangle (9-patch white mask tinted by `role`). outline: draw only a 1px outline.
function pgRound(parent as Object, x as Float, y as Float, w as Float, h as Float, r as Float, role as String, alpha = -1 as Integer, outline = false as Boolean) as Object
    poster = CreateObject("roSGNode", "Poster")
    radius = pgRadiusFor(h, r)
    smallest = h
    if w < smallest then smallest = w
    if radius = 82 and smallest < 160 then radius = 25
    if radius = 25 and smallest < 49 then radius = 12
    if radius = 14 and smallest < 29 then radius = 12
    if radius = 12 and smallest < 23 then radius = 6
    name = "round"
    if outline then name = "round-outline"
    poster.uri = "pkg:/images/" + name + "-r" + radius.ToStr() + ".9.png"
    poster.translation = [x, y]
    poster.width = w
    poster.height = h
    poster.blendColor = ThemeColor(role, alpha)
    ThemeSetRole(poster, role, alpha)
    ' A filled shape paints a background: name it a fill, stamped with its tint, so the export composites what lies under what follows.
    if not outline
        poster.id = "a11y|fill|" + radius.ToStr() + "|"
        A11yStamp(poster, true)
    end if
    parent.AppendChild(poster)
    return poster
end function

' A box drawn as its 1 px border only (a 9-patch with square corners), tinted by `role`.
function pgOutlineBox(parent as Object, x as Float, y as Float, w as Float, h as Float, role as String) as Object
    poster = CreateObject("roSGNode", "Poster")
    poster.uri = "pkg:/images/square-outline.9.png"
    poster.translation = [x, y]
    poster.width = w
    poster.height = h
    poster.blendColor = ThemeColor(role)
    ThemeSetRole(poster, role)
    parent.AppendChild(poster)
    return poster
end function

' Control semantics: the drawn bitmap of the control (its fill, laid just before this call at the same box) takes the id
' `a11y|role|radius|name` (ECP query/app-ui prints ids). A control with no drawn box gets a hit rectangle (pgHit) at its layout
' box, but only a control the viewer can focus or act on: a role that is no control (image, container) with nothing drawn gets nothing.
function pgMark(parent as Object, role as String, name as String, x as Float, y as Float, w as Float, h as Float, radius = 0 as Float) as Object
    id = "a11y|" + role + "|" + radius.ToStr() + "|" + name
    n = parent.getChildCount()
    for i = n - 1 to n - 3 step -1
        if i < 0 then exit for
        c = parent.getChild(i)
        if c.subtype() = "Poster" and c.hasField("themeRole") and (c.id = "" or Left(c.id, 10) = "a11y|fill|") and c.uri <> "" and Instr(1, c.uri, "outline") = 0 and c.uri <> invalid
            t = c.translation
            if Abs(t[0] - x) < 0.6 and Abs(t[1] - y) < 0.6 and Abs(c.width - w) < 0.6 and Abs(c.height - h) < 0.6
                c.id = id
                if role <> "image" then A11yStamp(c, true)
                return c
            end if
        end if
    end for
    if role = "image" or role = "container" then return CreateObject("roSGNode", "Group")
    return pgHit(parent, role, name, x, y, w, h, radius)
end function

' The hit rectangle of a control that is not drawn as one bitmap: the box the app focuses or acts on (the same box the focus target
' or the key handling uses), named for assistive tech. It paints nothing; the export lists it only because it is a control. A box
' that drives no focus or action must not be made with this call.
function pgHit(parent as Object, role as String, name as String, x as Float, y as Float, w as Float, h as Float, radius = 0 as Float) as Object
    mark = CreateObject("roSGNode", "Rectangle")
    mark.translation = [x, y]
    mark.width = w
    mark.height = h
    mark.color = "0x00000000"
    mark.id = "hit|" + role + "|" + radius.ToStr() + "|" + name
    parent.AppendChild(mark)
    return mark
end function

' A group node that holds one block of a page (its rule, text and controls): the block's box is the union its children measure.
function pgContainer(parent as Object) as Object
    g = CreateObject("roSGNode", "Group")
    g.id = "a11y|container|0|"
    parent.AppendChild(g)
    return g
end function

' A text glyph from the symbol fonts (arrows, play, check, chevron): a WebLabel at the web's text box. symbol = false draws Nunito Sans.
function pgGlyph(parent as Object, ch as String, x as Float, y as Float, size as Float, weight as Integer, role as String, symbol = true as Boolean) as Object
    g = CreateObject("roSGNode", "WebLabel")
    g.setFields({ size: size, weight: weight, symbol: symbol })
    g.text = ch
    g.color = ThemeColor(role)
    ThemeSetRole(g, role)
    g.translation = [x, y]
    parent.AppendChild(g)
    return g
end function

' Name a drawn bitmap (a pill, a panel) for assistive tech and stamp it with the colour it is tinted with.
function pgTag(node as Object, role as String, radius as Float, name = "" as String) as Object
    node.id = "a11y|" + role + "|" + radius.ToStr() + "|" + name
    A11yStamp(node, true)
    return node
end function

' Rename a control named by pgMark or pgTag, keeping its role, radius and stamped colour.
sub pgRename(node as Object, name as String)
    parts = node.id.Split("|")
    if parts.Count() < 4 then return
    node.id = parts[0] + "|" + parts[1] + "|" + parts[2] + "|" + name
end sub

' A flat wash: a solid bitmap tinted with a theme role (the web's gradient overlays, which are no background colour).
function pgTint(parent as Object, x as Float, y as Float, w as Float, h as Float, role as String) as Object
    poster = CreateObject("roSGNode", "Poster")
    poster.uri = "pkg:/images/solid.png"
    poster.loadDisplayMode = "scaleToFill"
    poster.translation = [x, y]
    poster.width = w
    poster.height = h
    poster.blendColor = ThemeColor(role)
    ThemeSetRole(poster, role)
    parent.AppendChild(poster)
    return poster
end function

function pgIcon(parent as Object, x as Float, y as Float, size as Integer, file as String, role as String, alpha = -1 as Integer) as Object
    poster = CreateObject("roSGNode", "Poster")
    poster.uri = "pkg:/images/" + file
    poster.translation = [x, y]
    poster.width = size
    poster.height = size
    poster.blendColor = ThemeColor(role, alpha)
    ThemeSetRole(poster, role, alpha)
    parent.AppendChild(poster)
    return poster
end function

function calendarSizedPosterUrl(url as String) as String
    ' Match the web calendar's sizedPosterUrl default: only the exact TMDB
    ' original path is changed, while other providers and URL suffixes stay intact.
    for each scheme in ["https://", "http://"]
        prefix = scheme + "image.tmdb.org/t/p/original/"
        if url.Left(prefix.Len()) = prefix
            tail = Mid(url, prefix.Len() + 1)
            pathEnd = tail.Len()
            queryAt = Instr(1, tail, "?")
            hashAt = Instr(1, tail, "#")
            if queryAt > 0 and queryAt - 1 < pathEnd then pathEnd = queryAt - 1
            if hashAt > 0 and hashAt - 1 < pathEnd then pathEnd = hashAt - 1
            if pathEnd > 0 then return scheme + "image.tmdb.org/t/p/w185/" + tail
        end if
    end for
    return url
end function

function calendarArtworkUrl(entry as Object) as String
    if entry = invalid then return ""
    if entry.poster_url <> invalid and entry.poster_url <> ""
        posterUrl = entry.poster_url
        ' A loopback art URL (the static server's art host) only works from the server's own machine: the stick uses the server proxy.
        loopback = Instr(1, posterUrl, "//127.0.0.1") > 0 or Instr(1, posterUrl, "//localhost") > 0
        if (posterUrl.Left(7) = "http://" or posterUrl.Left(8) = "https://") and not loopback
            return calendarSizedPosterUrl(posterUrl)
        end if
    end if
    if entry.work_id <> invalid and entry.work_id <> "" and m.serverUrl <> ""
        return m.serverUrl + "/api/v1/artwork/work/" + UrlEncode(entry.work_id) + "/poster"
    end if
    return ""
end function

sub trackCalendarArtworkPoster(poster as Object, url as String)
    if poster = invalid or m.artTelemetryEnabled <> true then return
    if m.pageKind <> "calendar" or (m.calendarView <> "week" and m.calendarView <> "agenda") then return
    if m.calendarArtPosters.Count() >= 256
        m.calendarArtPosterOverflow = true
        return
    end if
    slot = "calendar-r0-c" + m.calendarArtPosterIndex.ToStr()
    m.calendarArtPosterIndex += 1
    poster.AddField("calendarArtSlot", "string", false)
    poster.calendarArtSlot = slot
    poster.AddField("calendarArtGeneration", "integer", false)
    poster.calendarArtGeneration = 0
    poster.AddField("calendarArtVersion", "integer", false)
    poster.calendarArtVersion = 0
    poster.AddField("calendarArtHasSource", "boolean", false)
    poster.calendarArtHasSource = url <> ""
    poster.ObserveField("loadStatus", "onCalendarArtworkLoadStatus")
    m.calendarArtPosters.Push({ poster: poster, slot: slot })
end sub

function calendarEntriesHaveArtwork(entries as Object) as Boolean
    if entries = invalid then return false
    for each entry in entries
        if calendarArtworkUrl(entry) <> "" then return true
    end for
    return false
end function

sub calendarEmitArtManifest()
    if m.artTelemetryEnabled <> true or m.pageKind <> "calendar" or m.pageStatus <> "ready" then return
    if m.calendarView <> "week" and m.calendarView <> "agenda" then return

    generation = beginArtGeneration("calendar")
    m.artActiveGeneration = generation
    m.artActiveScope = "calendar"
    m.artActiveHasArt = m.calendarArtHasArt
    m.calendarArtVisibleSlots = {}
    visible = []
    overflow = m.calendarArtPosterOverflow or m.calendarArtPosters.Count() > 256
    bodyX = 0.0
    bodyY = 0.0
    if m.pageBody.translation <> invalid
        bodyX = m.pageBody.translation[0]
        bodyY = m.pageBody.translation[1]
    end if
    if not overflow
        for each record in m.calendarArtPosters
            poster = record.poster
            x = poster.translation[0] + bodyX
            y = poster.translation[1] + bodyY
            if artRectVisible(x, y, poster.width, poster.height)
                visible.Push({ poster: poster, slot: record.slot, x: x, y: y, width: poster.width, height: poster.height })
                if visible.Count() > 64
                    overflow = true
                    exit for
                end if
            end if
        end for
    end if

    if overflow
        ' More visible slots than the bounded manifest can prove: announce an
        ' unmatched expected slot so the opt-in gate fails closed.
        m.artExpectedSlots.Push("calendar-overflow")
        announceArtGeneration(generation, "calendar", m.artActiveHasArt)
        finishArtGeneration(generation, "calendar")
        return
    end if

    for each slot in visible
        poster = slot.poster
        poster.calendarArtGeneration = generation
        m.calendarArtVisibleSlots[slot.slot] = true
        emitArtSlot(generation, "calendar", slot.slot, poster.calendarArtHasSource, slot.x, slot.y, slot.width, slot.height, 0)
        emitCalendarArtworkStatus(poster)
    end for
    announceArtGeneration(generation, "calendar", m.artActiveHasArt)
    finishArtGeneration(generation, "calendar")
end sub

sub emitCalendarArtworkStatus(poster as Object)
    if poster = invalid then return
    if poster.calendarArtHasSource <> true
        emitArtStatus(poster.calendarArtGeneration, "calendar", poster.calendarArtSlot, "empty", poster.calendarArtVersion)
        return
    end if
    status = "pending"
    if poster.loadStatus = "ready"
        status = "ready"
    else if poster.loadStatus = "failed"
        status = "failed"
    end if
    emitArtStatus(poster.calendarArtGeneration, "calendar", poster.calendarArtSlot, status, poster.calendarArtVersion)
end sub

sub onCalendarArtworkLoadStatus(event as Object)
    poster = event.GetRoSGNode()
    if poster = invalid or poster.calendarArtGeneration < 1 then return
    if poster.calendarArtGeneration <> m.artActiveGeneration or m.artActiveScope <> "calendar" then return
    if m.calendarArtVisibleSlots[poster.calendarArtSlot] <> true then return
    emitCalendarArtworkStatus(poster)
end sub

function pgArtwork(parent as Object, x as Float, y as Float, w as Float, h as Float, url as String) as Object
    poster = CreateObject("roSGNode", "Poster")
    poster.translation = [x, y]
    poster.width = w
    poster.height = h
    poster.loadDisplayMode = "scaleToZoom"
    trackCalendarArtworkPoster(poster, url)
    if url <> ""
        headers = {}
        g = GetGlobalAA()
        if g.playarrArtHeaders <> invalid then headers = artworkHeaders(url, g.playarrArtHeaders)
        ' One agent per header set: creating and initialising one per poster made a full agenda redraw hit the execution timeout.
        if m.pgAgents = invalid then m.pgAgents = {}
        agentKey = FormatJson(headers)
        agent = m.pgAgents[agentKey]
        if agent = invalid
            agent = CreateObject("roHttpAgent")
            agent.SetCertificatesFile("common:/certs/ca-bundle.crt")
            agent.InitClientCertificates()
            if headers.Count() > 0 then agent.SetHeaders(headers)
            m.pgAgents[agentKey] = agent
        end if
        poster.SetHttpAgent(agent)
        poster.uri = url
    end if
    parent.AppendChild(poster)
    return poster
end function

' Register a focusable control (rect in canvas px) with an action name and optional payload.
sub pgFocusable(x as Float, y as Float, w as Float, h as Float, r as Float, action as String, data = invalid as Dynamic, scrolls = false as Boolean)
    m.pageItems.Push({ x: x, y: y, w: w, h: h, r: r, action: action, data: data, scrolls: scrolls })
end sub

' Pill button: width from the text. style "primary" (accent fill) or "secondary" (outlined). Returns the width.
function pgButtonWidth(parent as Object, text as String, padX as Float, h as Float, fontSize = 15 as Float, fontWeight = 700 as Integer) as Float
    probe = pgLabel(parent, 0, 0, 0, h, text, fontSize, fontWeight, "inkSoft")
    textW = probe.textWidth
    parent.removeChild(probe)
    return textW + padX * 2
end function

function pgButton(parent as Object, x as Float, y as Float, h as Float, text as String, style as String, action as String, data = invalid as Dynamic, padX = 21 as Float, scrolls = false as Boolean, fontSize = 15 as Float, fontWeight = 700 as Integer) as Float
    w = pgButtonWidth(parent, text, padX, h, fontSize, fontWeight)
    textRole = "inkSoft"
    if style = "primary"
        pgRound(parent, x, y, w, h, h / 2, "accent")
        textRole = "onAccent"
    else
        pgRound(parent, x, y, w, h, h / 2, "surface")
        pgRound(parent, x, y, w, h, h / 2, "line", -1, true)
    end if
    pgLabel(parent, x, y, w, h, text, fontSize, fontWeight, textRole, { horizAlign: "center", vertAlign: "center" })
    pgFocusable(x, y, w, h, h / 2, action, data, scrolls)
    return w
end function

' App-shell action column: every button that opens a side panel or creates something is a tile in ONE column at the right of the
' shell, stacked vertically (web .tv-filter-launcher stack); pages register their actions and never place them per page.
function shellActionX() as Float
    return 1845.5
end function

function shellActionY(slot as Integer) as Float
    return 151.2 + 84.9 * slot
end function

' Header action tile (web .tv-filter-launcher, the 30 September reference): 62 x 72, radius 14, a 1px line, an icon over a
' tiny label. Used for every header action (Calendar link, Filters).
' Shared page header pieces (web PageHeader): the round Back button, the title spec and the right-hand action tile. Every page
' (Pages, Library, Detail, Search) draws these here and nowhere else; clients/roku/tests/test_page_anatomy.py enforces it.
function pgBackButton(parent as Object, x as Float, name = "Back to Home" as String, role = "link" as String) as Object
    pgRound(parent, x, 56.3, 50, 50, 25, "surfaceStrong", 179)
    pgRound(parent, x, 56.3, 50, 50, 25, "line", -1, true)
    pgGlyph(parent, "←", x + 16.4, 69.19, 17.28, 720, "inkSoft")
    back = pgMark(parent, role, name, x, 56.2, 50, 50, 50)
    ' The web draws the arrow as a text glyph: the same box, reported as the text it is.
    return back
end function

function PageTitleSpec(text as String) as Object
    return { text: text, size: 33.6, weight: 580, tracking: -0.045 * 33.6, role: "ink", aria: "heading" }
end function

' The action tile's visuals only (Library draws its own focus ring); pgTile adds the focus target.
sub pgShellTile(parent as Object, x as Float, y as Float, label as String, icon as String)
    pgTag(pgRound(parent, x, y, 62, 72, 14, "surfaceStrong", 199), "fill", 14)
    pgRound(parent, x, y, 62, 72, 14, "line", -1, true)
    pgIcon(parent, x + 19, y + 15, 24, icon, "inkMuted")
    pgLabel(parent, x, y + 44.6, 62, 14, label, 8.26, 700, "inkMuted", { horizAlign: "center", tracking: 0.02 * 8.26 })
    pgMark(parent, "button", label, x, y, 62, 72, 14)
    pgMark(parent, "image", "", x + 19, y + 15, 24, 24, 0)
end sub

sub pgTile(parent as Object, x as Float, y as Float, label as String, icon as String, action as String, data = invalid as Dynamic)
    pgShellTile(parent, x, y, label, icon)
    pgFocusable(x, y, 62, 72, 14, action, data)
end sub

' Shell header shared by every page: round back button, title; panelX is where the right-hand panel starts (0 = none).
sub pageBegin(title as String, panelX as Float)
    clientsPage = m.pageKind = "clients"
    m.pageBody.removeChildrenIndex(m.pageBody.getChildCount(), 0)
    m.pageHead.removeChildrenIndex(m.pageHead.getChildCount(), 0)
    m.pageItems = []
    if m.pageKeepScroll <> true
        m.pageScrollY = 0
        m.pageScrollX = 0
        m.pageBody.translation = [0, 0]
    end if
    m.pagePanel.visible = panelX > 0
    m.pagePanelFade.visible = panelX > 0
    m.pagePanelTint.visible = panelX > 0
    if panelX > 0
        m.pagePanelFade.translation = [panelX, 0]
        m.pagePanel.translation = [panelX, 0]
        m.pagePanel.width = 1920 - panelX
        m.pagePanelTint.translation = [panelX + 260, 0]
        m.pagePanelTint.width = 1920 - panelX - 260
    end if
    if m.pageBg <> invalid then m.pageBg.visible = not clientsPage
    if m.clientsStageBg <> invalid then m.clientsStageBg.visible = clientsPage
    if m.clientsStageChrome <> invalid then m.clientsStageChrome.visible = clientsPage
    backX = 153.6
    if clientsPage then backX = 0
    backName = "Back to Home"
    if m.pageKind = "calendar" then backName = "Back to home"
    if m.pageKind = "settings" then backName = "Settings"
    backRole = "link"
    if m.pageKind = "settings" then backRole = "button"
    pgBackButton(m.pageHead, backX, backName, backRole)
    pgFocusable(backX, 56.3, 50, 50, 25, "back")
    if clientsPage
        pgFocusable(1552, 50, 144, 48, 24, "clientsTheme")
        pgFocusable(1710, 50, 168, 48, 24, "clientsLanguage")
        applyClientsChrome()
    else
        pgTrackedText(m.pageHead, 226.6, 58.2, 900, title, 33.6, 580, -0.045 * 33.6, "ink", false, "left", 1, 46, "heading")
    end if
end sub

sub pageEmptyState(x as Float, title as String, description as String)
    pgRound(m.pageBody, x, 89.6, 164, 164, 82, "surface", 138)
    pgRound(m.pageBody, x, 89.6, 164, 164, 82, "line", -1, true)
    pgIcon(m.pageBody, x + 62, 150, 40, "icon-empty.png", "brand")
    pgLabel(m.pageBody, x + 206, 133, 460, 36, title, 22, 700, "ink")
    pgLabel(m.pageBody, x + 206, 174, 230, 34, description, 11, 400, "inkMuted", { wrap: true, maxLines: 2 })
end sub

' ---------------------------------------------------------------------------
' Focus

sub pageFocusRender()
    if m.pageItems.Count() = 0
        m.pageRing.visible = false
        return
    end if
    if m.pageFocusIdx >= m.pageItems.Count() then m.pageFocusIdx = 0
    item = m.pageItems[m.pageFocusIdx]
    ' Section rows that fit on screen show unscrolled; only the last rows (ring below the screen edge) scroll the page.
    if item.action = "section" and item.y + item.h <= 1030 then m.pageScrollY = 0
    if item.scrolls = true
        ' Keep the focused control inside the visible band (the panel scrolls under the fixed header).
        top = item.y + m.pageScrollY
        bottom = item.y + item.h + m.pageScrollY
        if bottom > 1030 then m.pageScrollY = m.pageScrollY - (bottom - 1030)
        topLimit = 140
        if m.pageKind = "calendar" and m.calendarView = "agenda" then topLimit = 238
        if top < topLimit and m.pageScrollY < 0 then m.pageScrollY = m.pageScrollY + (topLimit - top)
        if m.pageScrollY > 0 then m.pageScrollY = 0
        m.pageBody.translation = [0, m.pageScrollY]
    end if
    if m.pageKind = "calendar" then calendarAgendaPin()
    ox = 0
    if item.sx = true
        ' Week view: scroll the columns sideways so the focused card stays on screen.
        if m.pageScrollX = invalid then m.pageScrollX = 0
        if item.x + item.w + m.pageScrollX > 1850 then m.pageScrollX = 1850 - (item.x + item.w)
        if item.x + m.pageScrollX < 154 then m.pageScrollX = 154 - item.x
        if m.pageScrollX > 0 then m.pageScrollX = 0
        m.pageBody.translation = [m.pageScrollX, m.pageBody.translation[1]]
        ox = m.pageScrollX
    else if m.pageScrollX <> invalid and m.pageScrollX <> 0 and m.pageKind = "calendar" and m.calendarView <> "week"
        m.pageScrollX = 0
        m.pageBody.translation = [0, m.pageBody.translation[1]]
    end if
    oy = 0
    if item.scrolls = true then oy = m.pageScrollY
    bottom = 0.0
    for each it in m.pageItems
        if it.scrolls = true and it.y + it.h > bottom then bottom = it.y + it.h
    end for
    if m.pageKind = "clients"
        m.pageFadeTop.visible = false
        m.pageFadeBottom.visible = false
    else
        pageFadesUpdate(bottom)
    end if
    radius = 25
    if item.r < 25 then radius = 12
    if m.pageKind = "clients"
        if item.action = "clientChoice" or item.action = "clientActive"
            m.pageRing.uri = "pkg:/images/clients-focus-ring.png"
        else
            m.pageRing.uri = "pkg:/images/round-ring-r" + radius.ToStr() + ".9.png"
        end if
        m.pageRing.translation = [item.x + ox - 5, item.y + oy - 5]
        m.pageRing.width = item.w + 10
        m.pageRing.height = item.h + 10
    else
        m.pageRing.uri = "pkg:/images/round-ring-r" + radius.ToStr() + ".9.png"
        ' Web focus outline: 3 px ring with a 2 px gap around the control box. The calendar header controls sit on the web boxes.
        gap = 3
        if m.pageKind = "calendar" and (item.action = "calToday" or item.action = "calView" or item.action = "calPrev" or item.action = "calNext") then gap = 5
        m.pageRing.translation = [item.x + ox - gap, item.y + oy - gap]
        m.pageRing.width = item.w + gap * 2
        m.pageRing.height = item.h + gap * 2
    end if
    if m.pageKind = "calendar"
        focusX = item.x + ox
        focusY = item.y + oy
        parityEmit("calendarFocus", item.action + "|" + focusX.ToStr() + "," + focusY.ToStr() + "," + item.w.ToStr() + "," + item.h.ToStr())
    end if
    m.pageRing.visible = not m.navDockMode
    pageOnFocus(item)
    if m.artTelemetryEnabled = true and m.pageKind = "calendar" then calendarEmitArtManifest()
end sub

sub pageOnFocus(item as Object)
    if m.pageKind = "calendar" and item.action = "entry"
        if m.calendarSelected <> item.data
            m.calendarSelected = item.data
            ' Re-render, keeping focus on the same entry.
            focusKey = item.data
            m.pageKeepScroll = true
            renderCalendar()
            m.pageKeepScroll = false
            for i = 0 to m.pageItems.Count() - 1
                if m.pageItems[i].action = "entry" and m.pageItems[i].data = focusKey then m.pageFocusIdx = i
            end for
            pageFocusRender()
        end if
    end if
end sub

function pageMoveFocus(dir as String) as Boolean
    if m.pageItems.Count() = 0 then return false
    cur = m.pageItems[m.pageFocusIdx]
    cx = cur.x + cur.w / 2
    cy = cur.y + cur.h / 2
    best = -1
    bestScore = 1000000.0
    forwardDeadZone = 4
    if m.pageKind = "calendar" then forwardDeadZone = 2
    for i = 0 to m.pageItems.Count() - 1
        if i <> m.pageFocusIdx
            it = m.pageItems[i]
            ix = it.x + it.w / 2
            iy = it.y + it.h / 2
            dx = ix - cx
            dy = iy - cy
            ok = false
            primary = 0.0
            cross = 0.0
            if dir = "right" and dx > forwardDeadZone
                ok = true : primary = dx : cross = Abs(dy)
            else if dir = "left" and dx < -forwardDeadZone
                ok = true : primary = -dx : cross = Abs(dy)
            else if dir = "down" and dy > forwardDeadZone
                ok = true : primary = dy : cross = Abs(dx)
            else if dir = "up" and dy < -forwardDeadZone
                ok = true : primary = -dy : cross = Abs(dx)
            end if
            if ok
                if m.pageKind = "calendar"
                    overlapStart = cur.y
                    overlapEnd = cur.y + cur.h
                    crossAxisSize = cur.h
                    if dir = "up" or dir = "down"
                        overlapStart = cur.x
                        overlapEnd = cur.x + cur.w
                        candidateStart = it.x
                        candidateEnd = it.x + it.w
                        crossAxisSize = cur.w
                        if it.w < crossAxisSize then crossAxisSize = it.w
                    else
                        candidateStart = it.y
                        candidateEnd = it.y + it.h
                        if it.h < crossAxisSize then crossAxisSize = it.h
                    end if
                    if candidateStart > overlapStart then overlapStart = candidateStart
                    if candidateEnd < overlapEnd then overlapEnd = candidateEnd
                    overlap = overlapEnd - overlapStart
                    if overlap < 0 then overlap = 0
                    coneAllowance = primary * 0.85 + crossAxisSize * 0.2
                    if overlap <= 0 and cross > coneAllowance then
                        ok = false
                    else
                        if overlap > 180 then overlap = 180
                        score = primary + cross * 4 - overlap * 0.55
                    end if
                else
                    ' Up/Down: a control directly below (its span overlaps this one's) is no sideways move, like web's focus order.
                    if (dir = "up" or dir = "down") and it.x < cur.x + cur.w and it.x + it.w > cur.x then cross = 0
                    score = primary + cross * 2.5
                end if
            end if
            if ok
                if score < bestScore
                    bestScore = score
                    best = i
                end if
            end if
        end if
    end for
    if best < 0 then return false
    m.pageFocusIdx = best
    pageFocusRender()
    return true
end function

function pageOnKey(key as String) as Boolean
    if m.navDockMode = true
        if key = "up" then return moveNavDockFocus(-1)
        if key = "down" then return moveNavDockFocus(1)
        if key = "right"
            m.navDockMode = false
            renderNavDockFocus()
            pageFocusRender()
            return true
        end if
        if key = "left" then return true
        if key = "OK"
            selectNavDockItem()
            return true
        end if
        if key = "back"
            m.navDockMode = false
            renderNavDockFocus()
            pageFocusRender()
            return true
        end if
        return false
    end if
    if key = "back"
        if m.pageKind = "household"
            loadProfiles()
        else if m.pageKind = "clients"
            if m.clientGuideOpen
                leaveClientDetailsToClientList()
            else
                leaveClientsToProfiles()
            end if
        else
            pageLeaveToHome()
        end if
        return true
    end if
    if key = "OK"
        if m.pageItems.Count() > 0 then pageActivate(m.pageItems[m.pageFocusIdx])
        return true
    end if
    if key = "up" or key = "down" or key = "left" or key = "right"
        if m.pageKind = "clients" and m.pageItems.Count() > 0
            action = m.pageItems[m.pageFocusIdx].action
            if action = "back" or action = "clientsTheme" or action = "clientsLanguage"
                if key = "right"
                    if action = "back"
                        focusClientsHeader("clientsTheme")
                    else if action = "clientsTheme"
                        focusClientsHeader("clientsLanguage")
                    end if
                    return true
                else if key = "left"
                    if action = "clientsLanguage"
                        focusClientsHeader("clientsTheme")
                    else if action = "clientsTheme"
                        focusClientsHeader("back")
                    end if
                    return true
                else if key = "down"
                    if action = "back" or action = "clientsTheme" or action = "clientsLanguage"
                        if m.clientGuideOpen and m.clientActiveId <> invalid
                            focusClientTile(m.clientActiveId)
                        else
                            m.pageFocusIdx = 3
                            pageFocusRender()
                        end if
                    end if
                    return true
                end if
                return true
            end if
            if key = "up" and (action = "clientChoice" or action = "clientActive") and m.pageItems[m.pageFocusIdx].y < 500
                focusClientsHeader("clientsTheme")
                return true
            end if
            if action = "clientActive" and (key = "left" or key = "right")
                direction = -1
                if key = "right" then direction = 1
                changeClientSelection(direction)
                return true
            end if
        end if
        if pageMoveFocus(key) then return true
        if m.pageKind = "clients" and m.clientGuideOpen and (key = "up" or key = "down")
            scrollClientDetails(key)
            return true
        end if
        if key = "left"
            if m.pageKind = "clients" then return true
            m.navDockMode = true
            m.navDockIndex = activeNavDockIndex()
            if m.navDockIndex < 0 then m.navDockIndex = firstEnabledNavIndex()
            renderNavDockFocus()
            m.pageRing.visible = false
        end if
        return true
    end if
    return false
end function

sub scrollClientDetails(direction as String)
    if m.clientsScrollBottom = invalid then return
    maxScroll = m.clientsScrollBottom - 1030
    if maxScroll < 0 then return
    oldY = m.pageScrollY
    if direction = "down"
        m.pageScrollY = m.pageScrollY - 300
    else
        m.pageScrollY = m.pageScrollY + 300
    end if
    if m.pageScrollY < -maxScroll then m.pageScrollY = -maxScroll
    if m.pageScrollY > 0 then m.pageScrollY = 0
    delta = m.pageScrollY - oldY
    m.pageBody.translation = [0, m.pageScrollY]
    if m.pageRing <> invalid and m.pageRing.visible
        ringY = m.pageRing.translation[1]
        m.pageRing.translation = [m.pageRing.translation[0], ringY + delta]
    end if
end sub

sub pageActivate(item as Object)
    action = item.action
    if action = "back"
        if m.pageKind = "clients"
            if m.clientGuideOpen
                leaveClientDetailsToClientList()
            else
                leaveClientsToProfiles()
            end if
        else
            pageLeaveToHome()
        end if
    else if m.pageKind = "watchlist"
        watchlistAction(item)
    else if m.pageKind = "calendar"
        calendarAction(item)
    else if m.pageKind = "settings"
        settingsAction(item)
    else if m.pageKind = "customise"
        customiseAction(item)
    else if m.pageKind = "household"
        householdAction(item)
    else if m.pageKind = "clients" and item.action = "clientsTheme"
        openPairingThemePicker()
    else if m.pageKind = "clients" and item.action = "clientsLanguage"
        openPairingLanguagePicker()
    else if m.pageKind = "clients" and action = "clientChoice"
        showClientDetails(item.data)
    else if m.pageKind = "clients" and action = "clientOpenLink"
        showClientLinkDialog(item.data)
    else if m.pageKind = "clients" and action = "clientsGuideInfo"
        showClientLinkDialog({ title: "Roku official developer guide", url: "https://developer.roku.com/dev/docs/developer-setup" })
    end if
end sub

' ---------------------------------------------------------------------------
' Entry points

sub openPage(kind as String)
    m.pageKind = kind
    if kind = "clients"
        m.clientGuideOpen = false
        m.clientActiveId = ""
        m.clientsContentBottom = 0
        m.clientsScrollBottom = 0
    end if
    parityEmit("page", kind)
    m.pageData = invalid
    m.pageStatus = "loading"
    showOnly("page")
    m.top.screenState = "page"
    renderNavDockFocus()
    m.pageFocusIdx = 0
    if kind = "watchlist"
        renderWatchlist()
        sendApi("watchlist", "GET", "/api/v1/watchlist", invalid, true)
    else if kind = "requests"
        renderRequests()
        sendApi("requests", "GET", "/api/v1/requests", invalid, true)
    else if kind = "calendar"
        m.calendarAnchor = invalid
        m.calendarView = "month"
        parityEmit("calendarView", m.calendarView)
        m.calendarFocusAction = ""
        m.calendarPlaceFirst = true
        m.calendarSelected = ""
        loadCalendar()
        renderCalendar()
    else if kind = "household"
        m.householdNote = ""
        renderHousehold()
    else if kind = "customise"
        renderCustomise()
        sendApi("railPrefs", "GET", "/api/v1/home/rails/preferences?lang=en", invalid, true)
    else if kind = "settings"
        sendApi("selfCaps", "GET", "/api/v1/users/me/capabilities", invalid, true)
        m.settingsPanel = "appearance"
        renderSettings()
        pageSettingsFocusDefault()
    else if kind = "clients"
        m.pageStatus = "ready"
        m.clientGuideOpen = false
        m.clientActiveId = ""
        renderClientsIndex()
    end if
    pageFocusRender()
    m.top.SetFocus(true)
end sub

' Page data arrives through onApiResult.
sub acceptPageData(action as String, data as Dynamic)
    if m.top.screenState <> "page" then return
    m.pageStatus = "ready"
    if action = "watchlist" and m.pageKind = "watchlist"
        m.pageData = data
        renderWatchlist()
    else if action = "requests" and m.pageKind = "requests"
        m.pageData = data
        renderRequests()
    else if action = "railPrefs" and m.pageKind = "customise"
        m.pageData = data
        renderCustomise()
    else if action = "calendar" and m.pageKind = "calendar"
        m.pageData = data
        m.calendarSelected = ""
        renderCalendar()
    end if
    pageFocusRender()
end sub

sub acceptPageFailure(action as String, result as Object)
    if m.top.screenState <> "page" then return
    m.pageStatus = "error"
    m.pageError = result.error
    if m.pageKind = "watchlist" then renderWatchlist()
    if m.pageKind = "requests" then renderRequests()
    if m.pageKind = "calendar" then renderCalendar()
    pageFocusRender()
end sub

' ---------------------------------------------------------------------------
' Watchlist and Requests (web TvEmptyState page with list rows)

function pageListItems(data as Dynamic) as Object
    if data = invalid then return []
    if GetInterface(data, "ifArray") <> invalid then return data
    if data.items <> invalid then return data.items
    return []
end function

sub renderWatchlist()
    pageBegin("Watchlist", 729.6)
    items = pageListItems(m.pageData)
    if m.pageStatus = "loading"
        pgLabel(m.pageBody, 912, 133, 600, 30, "Loading your watchlist…", 14, 400, "inkMuted")
    else if m.pageStatus = "error"
        pageEmptyState(911, "Couldn’t load your watchlist", m.pageError)
    else if items.Count() = 0
        pageEmptyState(911, "Your watchlist is empty", "Add titles from search or a title page to keep them here on every device.")
    else
        y = 96.0
        for each entry in items
            if y > 980 then exit for
            title = entry.title
            pgRound(m.pageBody, 786, y, 1048, 100, 12, "surfaceStrong")
            pgLabel(m.pageBody, 820, y + 18, 640, 30, title.title, 19, 700, "ink")
            meta = ""
            if title.year <> invalid then meta = title.year.ToStr()
            pgLabel(m.pageBody, 820, y + 56, 640, 24, meta, 13, 400, "inkMuted")
            pgButton(m.pageBody, 1580, y + 22, 56, "Open", "secondary", "wlOpen", entry)
            pgButton(m.pageBody, 1690, y + 22, 56, "Remove", "secondary", "wlRemove", entry)
            y = y + 116
        end for
    end if
end sub

sub watchlistAction(item as Object)
    entry = item.data
    if entry = invalid then return
    if item.action = "wlRemove"
        sendApi("watchlistRemove", "DELETE", "/api/v1/watchlist/" + UrlEncode(entry.title.title_key), invalid, true)
    else if item.action = "wlOpen"
        wid = invalid
        if entry.actions <> invalid
            for each a in entry.actions
                if a.work_id <> invalid and wid = invalid then wid = a.work_id
            end for
        end if
        if wid <> invalid then openWorkDetail({ id: wid, title: entry.title.title, kind: entry.title.kind }, "home")
    end if
end sub

sub renderRequests()
    pageBegin("Requests", 729.6)
    items = pageListItems(m.pageData)
    if m.pageStatus = "loading"
        pgLabel(m.pageBody, 924, 133, 600, 30, "Loading your requests…", 14, 400, "inkMuted")
    else if m.pageStatus = "error"
        pageEmptyState(923, "Couldn’t load your requests", m.pageError)
    else if items.Count() = 0
        pageEmptyState(923, "No requests yet", "Request a title that is not in the library and its progress shows up here.")
    else
        y = 96.0
        for each req in items
            if y > 980 then exit for
            pgRound(m.pageBody, 786, y, 1048, 100, 12, "surfaceStrong")
            pgLabel(m.pageBody, 820, y + 18, 900, 30, req.title, 19, 700, "ink")
            meta = requestStatusLabel(req.status)
            if req.year <> invalid then meta = req.year.ToStr() + "  ·  " + meta
            if req.requested_by <> invalid
                if req.mine = true
                    meta = meta + "  ·  by you"
                else
                    meta = meta + "  ·  by " + req.requested_by
                end if
            end if
            pgLabel(m.pageBody, 820, y + 56, 900, 24, meta, 13, 400, "inkMuted")
            y = y + 116
        end for
    end if
end sub

function requestStatusLabel(status as Dynamic) as String
    if status = "pending" then return "Pending"
    if status = "approved" then return "Approved"
    if status = "declined" then return "Declined"
    if status = "available" then return "Available"
    if status = "failed" then return "Failed"
    return "Unknown"
end function

' The Web /clients index is a standalone 4-column bubble grid, not an authenticated app-shell page.
sub applyClientsChrome()
    if m.clientsStageBg = invalid then return
    isLight = ResolvePairingTheme(m.themePreference) = "light"
    m.clientsStageBg.uri = "pkg:/images/profiles-bg.png"
    if isLight then m.clientsStageBg.uri = "pkg:/images/profiles-bg-light.png"
    tokens = ThemeTokens(ResolvePairingTheme(m.themePreference))
    if m.clientsThemeLabel <> invalid
        m.clientsThemeLabel.text = PairingThemeChromeLabel(m.themePreference, ResolvePairingLanguage(m.languagePreference))
        m.clientsThemeLabel.color = tokens.ink
        ThemeSetRole(m.clientsThemeLabel, "ink")
    end if
    if m.clientsLangLabel <> invalid
        m.clientsLangLabel.text = PairingLanguageChromeLabel(m.languagePreference)
        m.clientsLangLabel.color = tokens.ink
        ThemeSetRole(m.clientsLangLabel, "ink")
    end if
    suffix = ""
    if isLight then suffix = "-light"
    if m.clientsThemeIcon <> invalid then m.clientsThemeIcon.uri = "pkg:/images/pairing-icon-theme" + suffix + ".png"
    if m.clientsLangIcon <> invalid then m.clientsLangIcon.uri = "pkg:/images/pairing-icon-lang" + suffix + ".png"
    if m.clientsThemeChevron <> invalid then m.clientsThemeChevron.uri = "pkg:/images/pairing-icon-chevron" + suffix + ".png"
    if m.clientsLangChevron <> invalid then m.clientsLangChevron.uri = "pkg:/images/pairing-icon-chevron" + suffix + ".png"
    if m.clientsThemePill <> invalid then m.clientsThemePill.uri = pairingChromeUri("theme", false)
    if m.clientsLangPill <> invalid then m.clientsLangPill.uri = pairingChromeUri("lang", false)

    for each bubble in m.clientBubbles
        if bubble.fill <> invalid then ThemeSetRole(bubble.fill, "surfaceStrong")
        if bubble.border <> invalid
            line = ThemeColor("lineStrong")
            borderAlpha = Int((line and &hFF) * 0.66)
            bubble.border.blendColor = ThemeWithAlpha(line, borderAlpha)
        end if
        if bubble.icon <> invalid then bubble.icon.blendColor = clientPlatformIconColor(bubble.id)
    end for
end sub

function clientPlatformIconRole(clientId as String) as String
    if clientId = "vidaa" then return "brand"
    if clientId = "android" then return "clientAndroid"
    if clientId = "apple" or clientId = "harmony" or clientId = "server" then return "ink"
    if clientId = "webos" then return "clientWebOS"
    if clientId = "tizen" then return "clientTizen"
    if clientId = "roku" then return "clientRoku"
    if clientId = "chromecast" then return "clientChromecast"
    if clientId = "xbox" then return "clientXbox"
    if clientId = "firetv" then return "clientFireTV"
    return "ink"
end function

function clientPlatformIconColor(clientId as String) as Integer
    return ThemeColor(clientPlatformIconRole(clientId))
end function

sub centerClientsKicker()
    if m.clientsKicker = invalid then return
    width = m.clientsKicker.textWidth
    if width > 0 then m.clientsKicker.translation = [Int((1920 - width) / 2), 188]
end sub

sub centerClientsTitle()
    if m.clientsTitle = invalid then return
    width = m.clientsTitle.textWidth
    if width > 0 then m.clientsTitle.translation = [Int((1920 - width) / 2), 198]
end sub

' Web's shared client order is used for both the four-column landing grid and the detail coverflow.
function clientsIds() as Object
    return ["vidaa", "android", "apple", "webos", "tizen", "roku", "chromecast", "xbox", "harmony", "firetv", "server"]
end function

function clientsIndexOf(clientId as String) as Integer
    ids = clientsIds()
    for i = 0 to ids.Count() - 1
        if ids[i] = clientId then return i
    end for
    return -1
end function

function clientCoverflowPosition(offset as Integer) as Float
    magnitude = Abs(offset)
    position = 0.0
    stepSize = 1.0
    for i = 0 to magnitude - 1
        position = position + stepSize
        stepSize = stepSize * 0.55
    end for
    if offset < 0 then position = -position
    return position
end function

function clientCoverflowScale(offset as Integer) as Float
    magnitude = Abs(offset)
    if magnitude = 0 then return 1.22
    scale = 0.87 - (magnitude - 1) * 0.13
    if scale < 0.4 then scale = 0.4
    return scale
end function

sub drawClientBubble(clientId as String, x as Float, y as Float, size as Float)
    fill = CreateObject("roSGNode", "Poster")
    fill.uri = "pkg:/images/clients-bubble.png"
    fill.translation = [x, y]
    fill.width = size
    fill.height = size
    fill.blendColor = ThemeColor("surfaceStrong")
    ThemeSetRole(fill, "surfaceStrong")
    m.pageBody.AppendChild(fill)

    border = CreateObject("roSGNode", "Poster")
    border.uri = "pkg:/images/clients-bubble-border.png"
    border.translation = [x, y]
    border.width = size
    border.height = size
    m.pageBody.AppendChild(border)

    icon = CreateObject("roSGNode", "Poster")
    icon.uri = "pkg:/images/client-icon-" + clientId + ".png"
    iconSize = size * 0.48
    if clientId = "harmony" then iconSize = size * 0.62
    icon.translation = [x + (size - iconSize) / 2, y + (size - iconSize) / 2]
    icon.width = iconSize
    icon.height = iconSize
    icon.blendColor = clientPlatformIconColor(clientId)
    m.pageBody.AppendChild(icon)
    m.clientBubbles.Push({ id: clientId, fill: fill, border: border, icon: icon })
end sub

sub renderClientTrack(activeId as String)
    ids = clientsIds()
    if activeId = ""
        columns = 4
        rows = 3
        tileSize = 220.0
        pitch = 286.0
        for i = 0 to ids.Count() - 1
            row = Int(i / columns)
            col = i - row * columns
            itemsInRow = columns
            if row = rows - 1 then itemsInRow = ids.Count() - row * columns
            offsetX = col - (itemsInRow - 1) / 2.0
            offsetY = row - (rows - 1) / 2.0
            x = 960 + offsetX * pitch - tileSize / 2
            y = 770 + offsetY * pitch - tileSize / 2
            drawClientBubble(ids[i], x, y, tileSize)
            pgFocusable(x, y, tileSize, tileSize, tileSize / 2, "clientChoice", ids[i], true)
        end for
        return
    end if

    selected = clientsIndexOf(activeId)
    total = ids.Count()
    tileSize = 220.0
    spacing = tileSize * 1.15
    for layer = 5 to 0 step -1
        offsets = [0]
        if layer > 0 then offsets = [-layer, layer]
        for each offset in offsets
            idx = selected + offset
            while idx < 0
                idx = idx + total
            end while
            while idx >= total
                idx = idx - total
            end while
            size = tileSize * clientCoverflowScale(offset)
            x = 960 + clientCoverflowPosition(offset) * spacing - size / 2
            y = 494 - size / 2
            drawClientBubble(ids[idx], x, y, size)
            if offset = 0
                pgFocusable(x, y, size, size, size / 2, "clientActive", activeId, true)
            end if
        end for
    end for
end sub

sub renderClientsHeader()
    m.clientsKicker = CreateObject("roSGNode", "TrackedText")
    m.clientsKicker.ObserveField("textWidth", "centerClientsKicker")
    m.clientsKicker.spec = { text: "PLAYARR CLIENTS", size: 12, weight: 760, tracking: 2.16, role: "inkMuted", upper: true }
    m.clientsKicker.translation = [890, 188]
    centerClientsKicker()
    m.pageBody.AppendChild(m.clientsKicker)

    m.clientsTitle = CreateObject("roSGNode", "TrackedText")
    m.clientsTitle.ObserveField("textWidth", "centerClientsTitle")
    m.clientsTitle.spec = { text: "Watch your way.", size: 81, weight: 500, tracking: -5.83, role: "ink" }
    m.clientsTitle.translation = [700, 198]
    centerClientsTitle()
    m.pageBody.AppendChild(m.clientsTitle)
end sub

sub renderClientsIndex()
    pageBegin("", 0)
    m.clientBubbles = []
    renderClientsHeader()
    renderClientTrack("")
    applyClientsChrome()
    m.pageFocusIdx = 3 ' Back, theme and language precede the default first platform.
    pageFocusRender()
end sub

function clientMetadata(clientId as String) as Object
    data = { name: "", platform: "", description: "", status: "Coming soon" }
    if clientId = "vidaa"
        data = { name: "Hisense VIDAA", platform: "Hisense smart TVs", description: "The hosted custom store can add a Playarr launcher tile when used with a compatible DNS or interception setup.", status: "Available · Experimental install" }
    else if clientId = "android"
        data = { name: "Android", platform: "Phones, tablets and TVs", description: "The same responsive APK detects phones, tablets, Android TV and Google TV, then selects touch or remote navigation automatically.", status: "Available" }
    else if clientId = "apple"
        data = { name: "Apple", platform: "iPhone, iPad and Apple TV", description: "The native Apple client is coming soon; a distributable signed release is not available yet.", status: "Coming soon" }
    else if clientId = "webos"
        data = { name: "LG webOS", platform: "LG smart TVs", description: "The webOS app packages Playarr's full TV interface, server pairing, remote navigation and playback in an installable IPK for LG televisions.", status: "Available · Developer preview" }
    else if clientId = "tizen"
        data = { name: "Samsung Tizen", platform: "Samsung smart TVs", description: "The Tizen app packages Playarr's full TV interface, server pairing, remote navigation and AVPlay playback in a Samsung TV widget.", status: "Available · Developer preview" }
    else if clientId = "roku"
        data = { name: "Roku TV", platform: "Roku televisions", description: "The preview ZIP is the complete Roku channel bundle. Roku's development installer expects the archive itself, so keep it zipped.", status: "Available · Experimental install" }
    else if clientId = "chromecast"
        data = { name: "Chromecast", platform: "Chromecast built-in devices", description: "The Chromecast sender and receiver are built and tested for the Playarr web and Android apps, with an iOS sender in progress. Casting is not live yet: it needs a receiver registered with the Google Cast Developer Console before any real device can use it.", status: "Coming soon" }
    else if clientId = "xbox"
        data = { name: "Xbox", platform: "Xbox Series X|S and Xbox One", description: "The native Xbox client is in development. It will install as a signed package, so no release is available to download yet.", status: "Coming soon" }
    else if clientId = "harmony"
        data = { name: "HarmonyOS", platform: "Huawei phones, tablets and Vision TVs", description: "The native HarmonyOS client is in development. It will install as a signed package, so no release is available to download yet.", status: "Coming soon" }
    else if clientId = "firetv"
        data = { name: "Fire TV", platform: "Amazon Fire TV devices", description: "The native Fire TV client is in development. It will install as a signed package, so no release is available to download yet.", status: "Coming soon" }
    else if clientId = "server"
        data = { name: "Playarr Server", platform: "Linux, Docker and Kubernetes hosts", description: "Playarr Server catalogues your library from the library sources you already run, generates thumbnails, probes audio and subtitle tracks and transcodes on demand. Every Playarr client on this page connects to it. Your media stays on your own hardware.", status: "Release 0.1.0 · Linux and Docker" }
    end if
    return data
end function

function centeredClientButton(y as Float, label as String, url as String, style = "primary" as String) as Float
    width = pgButtonWidth(m.pageBody, label, 16, 44, 13, 720)
    x = 960 - width / 2
    return pgButton(m.pageBody, x, y, 44, label, style, "clientOpenLink", { title: label, url: url }, 16, true, 13, 720)
end function

sub clientActionPair(y as Float, firstLabel as String, firstUrl as String, secondLabel as String, secondUrl as String)
    gap = 12.0
    firstWidth = pgButtonWidth(m.pageBody, firstLabel, 16, 44, 13, 720)
    secondWidth = pgButtonWidth(m.pageBody, secondLabel, 16, 44, 13, 720)
    x = 960 - (firstWidth + gap + secondWidth) / 2
    pgButton(m.pageBody, x, y, 44, firstLabel, "primary", "clientOpenLink", { title: firstLabel, url: firstUrl }, 16, true, 13, 720)
    pgButton(m.pageBody, x + firstWidth + gap, y, 44, secondLabel, "secondary", "clientOpenLink", { title: secondLabel, url: secondUrl }, 16, true, 13, 720)
end sub

sub drawClientPanel(x as Float, y as Float, w as Float, h as Float, safety = false as Boolean)
    if safety
        pgRound(m.pageBody, x, y, w, h, 28, "surfaceStrong", 204)
    else
        line = ThemeColor("lineStrong")
        borderAlpha = Int((line and &hFF) * 0.68)
        pgRound(m.pageBody, x, y, w, h, 28, "surfaceStrong", 184)
        pgRound(m.pageBody, x, y, w, h, 28, "lineStrong", borderAlpha, true)
    end if
end sub

sub drawClientPackageNote(x as Float, y as Float, w as Float, h as Float, text as String, fontSize as Integer, maxLines as Integer)
    line = ThemeColor("lineStrong")
    borderAlpha = Int((line and &hFF) * 0.56)
    pgRound(m.pageBody, x, y, w, h, 16, "surface", 184)
    pgRound(m.pageBody, x, y, w, h, 16, "lineStrong", borderAlpha, true)
    pgLabel(m.pageBody, x + 20, y + 14, w - 40, h - 28, text, fontSize, 400, "inkSoft", { horizAlign: "center", wrap: true, maxLines: maxLines })
end sub

sub clientSectionHeading(y as Float, number as String, kicker as String, title as String)
    pgLabel(m.pageBody, 530, y, 36, 22, number, 11, 700, "inkMuted", { mono: true })
    pgLabel(m.pageBody, 580, y, 780, 18, UCase(kicker), 10, 800, "brandInk")
    pgLabel(m.pageBody, 580, y + 24, 920, 42, title, 30, 500, "ink")
end sub

sub serverSectionHeading(panelY as Float, number as String, kicker as String, title as String)
    pgLabel(m.pageBody, 548, panelY + 51, 34, 20, number, 11, 700, "inkMuted", { mono: true })
    pgTrackedText(m.pageBody, 598, panelY + 48, 770, kicker, 12, 780, 1.68, "brandInk", true, "left", 1, 16)
    pgTrackedText(m.pageBody, 598, panelY + 58, 770, title, 59, 500, -3.54, "ink", false, "left", 2, 59)
end sub

sub clientInstallStep(x as Float, y as Float, number as String, title as String, description as String)
    line = ThemeColor("lineStrong")
    lineAlpha = Int((line and &hFF) * 0.62)
    pgRound(m.pageBody, x, y, 430, 190, 18, "surface", 189)
    pgRound(m.pageBody, x, y, 430, 190, 18, "lineStrong", lineAlpha, true)
    pgLabel(m.pageBody, x + 22, y + 18, 38, 20, number, 11, 700, "inkMuted", { mono: true })
    pgLabel(m.pageBody, x + 74, y + 16, 326, 48, title, 17, 700, "ink", { wrap: true, maxLines: 2 })
    pgLabel(m.pageBody, x + 74, y + 70, 326, 108, description, 13, 400, "inkSoft", { wrap: true, maxLines: 6 })
end sub

sub showClientDetails(clientId as String)
    m.clientActiveId = clientId
    m.clientGuideOpen = true
    showOnly("page")
    renderClientDetails(clientId)
    focusClientTile(clientId)
    m.top.SetFocus(true)
end sub

sub changeClientSelection(direction as Integer)
    ids = clientsIds()
    current = clientsIndexOf(m.clientActiveId)
    if current < 0 then return
    current = current + direction
    if current < 0 then current = ids.Count() - 1
    if current >= ids.Count() then current = 0
    m.clientActiveId = ids[current]
    renderClientDetails(m.clientActiveId)
    focusClientTile(m.clientActiveId)
    m.top.SetFocus(true)
end sub

sub focusClientTile(clientId as String)
    for i = 0 to m.pageItems.Count() - 1
        if m.pageItems[i].action = "clientActive" and m.pageItems[i].data = clientId
            m.pageFocusIdx = i
            pageFocusRender()
            return
        end if
    end for
end sub

sub renderClientSummary(clientId as String, info as Object)
    panelHeight = 495
    if clientId = "roku" then panelHeight = 563
    if clientId = "android" then panelHeight = 379
    if clientId = "webos" then panelHeight = 674
    if clientId = "tizen" then panelHeight = 760
    if clientId = "server" then panelHeight = 967
    drawClientPanel(580, 700, 760, panelHeight)
    if clientId = "android"
        pgTrackedText(m.pageBody, 629, 750, 662, "Android", 12, 760, 2.13, "inkMuted", true, "center", 1, 16)
        pgTrackedText(m.pageBody, 629, 763, 662, "One Android app. Every screen.", 64, 500, -3.84, "ink", false, "center", 2, 64)
        pgLabel(m.pageBody, 729, 919, 462, 44, info.description, 14, 400, "inkSoft", { horizAlign: "center", wrap: true, maxLines: 2 })
        return
    end if

    logo = CreateObject("roSGNode", "Poster")
    logo.uri = "pkg:/images/clients-bubble.png"
    logo.translation = [868, 750]
    logo.width = 184
    logo.height = 184
    logo.blendColor = ThemeColor("surfaceStrong", 199)
    ThemeSetRole(logo, "surfaceStrong", 199)
    m.pageBody.AppendChild(logo)
    logoBorder = CreateObject("roSGNode", "Poster")
    logoBorder.uri = "pkg:/images/clients-bubble-border.png"
    logoBorder.translation = [868, 750]
    logoBorder.width = 184
    logoBorder.height = 184
    line = ThemeColor("lineStrong")
    borderAlpha = Int((line and &hFF) * 0.66)
    logoBorder.blendColor = ThemeWithAlpha(line, borderAlpha)
    ThemeSetRole(logoBorder, "lineStrong", borderAlpha)
    m.pageBody.AppendChild(logoBorder)
    logoMark = CreateObject("roSGNode", "Poster")
    logoMark.uri = "pkg:/images/client-icon-" + clientId + ".png"
    iconSize = 88
    logoMark.translation = [960 - iconSize / 2, 842 - iconSize / 2]
    logoMark.width = iconSize
    logoMark.height = iconSize
    logoMark.blendColor = clientPlatformIconColor(clientId)
    ThemeSetRole(logoMark, clientPlatformIconRole(clientId))
    m.pageBody.AppendChild(logoMark)
    platform = info.platform
    if clientId = "server" then platform = "Server, not a playback app"
    pgTrackedText(m.pageBody, 629, 958, 662, platform, 12, 760, 2.13, "inkMuted", true, "center", 1, 18)

    title = info.name
    if clientId = "webos" then title = "Playarr for LG webOS."
    if clientId = "tizen" then title = "Playarr for Samsung Tizen."
    if clientId = "server" then title = "Playarr Server."
    titleHeight = 64
    if clientId = "tizen" then titleHeight = 128
    titleY = 983
    ' SceneGraph Label top alignment includes more font ascent space than the Web line box.
    ' Keep titleY as the CSS line-box anchor for following content, but offset visible glyphs up to match it.
    pgTrackedText(m.pageBody, 629, titleY - 12, 662, title, 64, 500, -3.84, "ink", false, "center", 2, 64)

    descriptionY = titleY + titleHeight + 16
    descriptionW = 462
    descriptionHeight = 44
    descriptionSize = 14
    descriptionLines = 2
    if clientId = "webos" or clientId = "tizen" or clientId = "server"
        descriptionW = 512
        descriptionSize = 14
    end if
    if clientId = "server"
        descriptionHeight = 88
        descriptionLines = 4
    else if clientId = "chromecast" or clientId = "xbox" or clientId = "harmony" or clientId = "firetv"
        descriptionHeight = 88
        descriptionLines = 4
    end if
    pgLabel(m.pageBody, 960 - descriptionW / 2, descriptionY, descriptionW, descriptionHeight, info.description, descriptionSize, 400, "inkSoft", { horizAlign: "center", wrap: true, maxLines: descriptionLines })

    statusText = info.status
    if clientId = "webos" or clientId = "tizen" then statusText = "Developer preview"
    statusY = descriptionY + descriptionHeight + 20
    pgTrackedText(m.pageBody, 629, statusY, 662, statusText, 11, 780, 1.3, "inkSoft", true, "center", 1, 17)

    if clientId = "webos" or clientId = "tizen"
        note = "A WGT must carry valid Samsung/Tizen signatures for its target install path. The package is shown when a compatible signed artifact has been published; otherwise build with your own certificate profile."
        noteHeight = 117
        if clientId = "webos"
            note = "The package button serves the latest developer IPK only after one has been published. If it is unavailable, build the same IPK from source with the commands below."
            noteHeight = 95
        end if
        noteY = statusY + 36
        drawClientPackageNote(729, noteY, 462, noteHeight, note, 14, 5)
    end if
end sub

sub renderClientDetails(clientId as String)
    pageBegin("", 0)
    m.clientBubbles = []
    renderClientsHeader()
    renderClientTrack(clientId)
    info = clientMetadata(clientId)
    if clientId <> "vidaa" then renderClientSummary(clientId, info)

    if clientId = "roku"
        centeredClientButton(1171, "Download Roku ZIP", "https://playarr.app/downloads/roku/playarr-roku.zip")
    else if clientId = "android"
        centeredClientButton(987, "Download Android APK", "https://playarr.app/downloads/android/playarr-android.apk")
    else if clientId = "webos"
        clientActionPair(1282, "Download LG webOS IPK", "https://playarr.app/downloads/webos/playarr-webos.ipk", "Open source and README", "https://github.com/ThomasMcFarlane/playarr/tree/main/clients/tv-web/apps/tv-webos")
    else if clientId = "tizen"
        clientActionPair(1368, "Download signed Samsung WGT", "https://playarr.app/downloads/tizen/playarr-tizen.wgt", "Open source and README", "https://github.com/ThomasMcFarlane/playarr/tree/main/clients/tv-web/apps/tv-tizen")
    else if clientId = "server"
        drawClientPackageNote(729, 1207, 462, 88, "Prebuilt Linux tarballs (x86-64 and ARM64) and a public container image are published with every release. Each tarball holds the server, the Admin UI, the licence and example systemd units. Pick the build for your CPU.", 12, 4)
        clientActionPair(1318, "Download Linux x86-64 (.tar.gz)", "https://playarr.app/downloads/server/playarr-server-linux-amd64.tar.gz", "Download Linux ARM64 (.tar.gz)", "https://playarr.app/downloads/server/playarr-server-linux-arm64.tar.gz")
        pgLabel(m.pageBody, 629, 1378, 662, 19, "LINUX-AMD64", 12, 760, "inkMuted")
        pgButton(m.pageBody, 1110, 1380, 44, "SHA-256 checksum file", "secondary", "clientOpenLink", { title: "SHA-256 checksum file, x86-64", url: "https://playarr.app/downloads/server/playarr-server-linux-amd64.tar.gz.sha256" }, 16, true, 13, 720)
        pgLabel(m.pageBody, 629, 1428, 662, 19, "LINUX-ARM64", 12, 760, "inkMuted")
        pgButton(m.pageBody, 1110, 1430, 44, "SHA-256 checksum file", "secondary", "clientOpenLink", { title: "SHA-256 checksum file, ARM64", url: "https://playarr.app/downloads/server/playarr-server-linux-arm64.tar.gz.sha256" }, 16, true, 13, 720)
        drawClientPackageNote(729, 1480, 462, 117, "Check the download with sha256sum before you run it. Needs 64-bit Linux with glibc 2.39 or newer (Debian 13, Ubuntu 24.04 or newer) and ffmpeg on the PATH; the container image has everything included.", 12, 5)
    end if

    m.clientsContentBottom = 1280
    if clientId = "android" then m.clientsContentBottom = 1080
    if clientId = "roku" then m.clientsContentBottom = 2178
    if clientId = "vidaa" then m.clientsContentBottom = 2040
    if clientId = "webos" or clientId = "tizen" then m.clientsContentBottom = 2200
    if clientId = "server" then m.clientsContentBottom = 4513
    if clientId = "roku"
        renderRokuClientGuide()
    else if clientId = "vidaa"
        renderVidaaClientGuide()
    else if clientId = "webos" or clientId = "tizen"
        renderSmartTvClientGuide(clientId)
    else if clientId = "server"
        renderServerClientGuide()
    end if
    pgLabel(m.pageBody, 560, m.clientsContentBottom + 60, 800, 26, "One library. Every screen. Your server stays yours.", 12, 400, "inkSoft", { horizAlign: "center" })
    m.clientsScrollBottom = m.clientsContentBottom + 86
    applyClientsChrome()
end sub

sub showClientLinkDialog(info as Object)
    if info = invalid then return
    dialog = CreateObject("roSGNode", "Dialog")
    dialog.title = info.title
    dialog.message = "Roku has no web browser or package installer for this link. On a phone or computer, open: " + info.url
    dialog.buttons = ["OK"]
    dialog.ObserveField("buttonSelected", "onSimpleDialogButton")
    m.top.dialog = dialog
end sub

sub renderRokuClientGuide()
    y = 1340
    clientSectionHeading(y, "01", "Developer-mode sideload", "Install Playarr on your Roku")
    pgLabel(m.pageBody, 580, y + 78, 900, 48, "Keep the Roku and the phone or computer used for installation on the same local network. You will need the Roku remote, the ZIP above and a developer password you create on the TV.", 14, 400, "inkSoft", { wrap: true, maxLines: 2 })
    drawClientPanel(500, y + 122, 920, 486)
    clientInstallStep(540, y + 220, "01", "Enable Developer Mode", "On the Roku remote, press Home three times, Up twice, then Right, Left, Right, Left, Right. Note the URL shown, enable the Development Application Installer, accept the agreement and create a password. The Roku will restart.")
    clientInstallStep(970, y + 220, "02", "Open the web installer", "From a phone or computer on the same network, open the URL shown on the TV. Sign in with the username rokudev and the developer password you created.")
    clientInstallStep(540, y + 422, "03", "Upload the ZIP unchanged", "Choose Upload, select playarr-roku.zip without extracting it, then choose Install. Roku launches Playarr when the sideload finishes.")
    clientInstallStep(970, y + 422, "04", "Connect Playarr", "Enter your Playarr Server base URL, follow the code shown on the TV to authorise the Roku, then choose a household profile.")
    pgButton(m.pageBody, 700, y + 620, 48, "Open Roku's official developer guide", "secondary", "clientOpenLink", { title: "Roku official developer guide", url: "https://developer.roku.com/dev/docs/developer-setup" }, 18, true)
    drawClientPanel(500, y + 684, 920, 154, true)
    pgLabel(m.pageBody, 540, y + 704, 840, 18, "IMPORTANT", 10, 800, "brandInk")
    pgLabel(m.pageBody, 540, y + 732, 840, 34, "Only one sideloaded app can be installed.", 22, 650, "ink")
    pgLabel(m.pageBody, 540, y + 772, 830, 48, "Installing another development app replaces Playarr. If Roku rejects an identical version, remove the existing sideloaded app and install the ZIP again.", 13, 400, "inkSoft", { wrap: true, maxLines: 3 })
end sub

sub renderVidaaClientGuide()
    yOff = -660
    pgLabel(m.pageBody, 610, 1360 + yOff, 680, 18, "HISENSE VIDAA", 10, 800, "brandInk", { horizAlign: "center" })
    pgLabel(m.pageBody, 560, 1388 + yOff, 780, 56, "Put Playarr on your home screen.", 38, 500, "ink", { horizAlign: "center" })
    pgLabel(m.pageBody, 580, 1454 + yOff, 740, 60, "Compatible VIDAA TVs can install a Playarr launcher through the Playarr custom store. You choose and operate the DNS or interception method; Playarr hosts only the store assets.", 14, 400, "inkSoft", { horizAlign: "center", wrap: true, maxLines: 3 })
    drawClientPanel(580, 1528 + yOff, 760, 88, true)
    pgLabel(m.pageBody, 610, 1544 + yOff, 700, 58, "Firmware support varies. Your chosen setup must present the store as vidaahub.com and handle any required certificate trust; some TVs omit the installation API entirely.", 13, 400, "inkSoft", { wrap: true, maxLines: 3 })
    clientSectionHeading(1644 + yOff, "01", "Custom app store", "Use the Playarr store")
    pgLabel(m.pageBody, 580, 1720 + yOff, 860, 48, "Playarr publishes the fixed, Playarr-only custom store at the address below. Configure your own compatible DNS, proxy or self-hosted interception setup to present it to the television.", 14, 400, "inkSoft", { wrap: true, maxLines: 2 })
    centeredClientButton(1780 + yOff, "Open custom store", "https://playarr.app/vidaa-store/", "primary")
    pgLabel(m.pageBody, 930, 1782 + yOff, 480, 48, "Playarr does not operate a public DNS resolver. You remain in control of the DNS method and restore your normal settings after installation.", 13, 400, "inkSoft", { wrap: true, maxLines: 2 })
    clientSectionHeading(1850 + yOff, "02", "On your router and TV", "Install Playarr")
    pgLabel(m.pageBody, 580, 1920 + yOff, 840, 48, "Choose a trusted DNS or interception setup, install the Playarr-only launcher, then return your router or TV to automatic DNS.", 14, 400, "inkSoft", { wrap: true, maxLines: 2 })
    drawClientPanel(500, 1980 + yOff, 920, 442)
    clientInstallStep(540, 2000 + yOff, "01", "Set the temporary DNS", "Choose a trusted DNS or interception setup that can present the custom store as vidaahub.com. Enter its resolver address in your router or TV and keep every other network setting unchanged.")
    clientInstallStep(970, 2000 + yOff, "02", "Open the VIDAA portal", "On the TV, open the VIDAA store or browser route used by your chosen setup. Accept a certificate warning only when you understand and trust that setup.")
    clientInstallStep(540, 2202 + yOff, "03", "Choose Install Playarr", "Confirm the Playarr-only installation on the TV. Do not switch off the television while the launcher tile is being written.")
    clientInstallStep(970, 2202 + yOff, "04", "Restart and restore DNS", "Restart the TV, confirm that Playarr opens, then return your router or TV to automatic DNS immediately.")
    drawClientPanel(580, 2440 + yOff, 760, 156, true)
    pgLabel(m.pageBody, 620, 2460 + yOff, 680, 24, "IMPORTANT", 10, 800, "brandInk")
    pgLabel(m.pageBody, 620, 2492 + yOff, 680, 38, "Restore automatic DNS after installation.", 18, 500, "ink")
    pgLabel(m.pageBody, 620, 2534 + yOff, 680, 48, "Your chosen resolver is only needed for installation. Restoring your normal DNS keeps everyday browsing private and reliable; the installed Playarr tile will continue to work.", 13, 400, "inkSoft", { wrap: true, maxLines: 3 })
end sub

sub clientCommandBlock(x as Float, y as Float, w as Float, h as Float, label as String, commands as String)
    pgRound(m.pageBody, x, y, w, h, 12, "surfaceStrong", 210)
    pgRound(m.pageBody, x, y, w, h, 12, "line", 156, true)
    pgLabel(m.pageBody, x + 14, y + 10, w - 28, 16, label, 9, 800, "inkMuted")
    pgLabel(m.pageBody, x + 14, y + 30, w - 28, h - 38, commands, 9, 400, "ink", { mono: true, wrap: true, maxLines: 16 })
end sub

sub renderSmartTvClientGuide(clientId as String)
    isWebOS = clientId = "webos"
    brand = "Samsung"
    device = "Samsung TV"
    title = "Install Playarr on your Samsung TV"
    installDescription = "Use a 2022-or-newer Samsung television running Tizen 6.5 or newer, and keep it on the same local network as the computer. You need Tizen Studio with the Samsung TV extensions, a valid certificate profile and either a compatible signed WGT above or one you sign from source."
    officialUrl = "https://developer.samsung.com/smarttv/develop/getting-started/using-sdk/tv-device.html"
    sourceUrl = "https://github.com/ThomasMcFarlane/playarr/tree/main/clients/tv-web/apps/tv-tizen"
    appId = "StrmarrTV1.Playarr Server"
    if isWebOS
        brand = "LG"
        device = "LG TV"
        title = "Install Playarr on your LG TV"
        installDescription = "Use an LG television running webOS 23 or newer, and keep it on the same local network as the computer. You need an LG developer account, the Developer Mode app, the webOS CLI and either the published IPK above or a package you build from source."
        officialUrl = "https://webostv.developer.lge.com/develop/getting-started/developer-mode-app"
        sourceUrl = "https://github.com/ThomasMcFarlane/playarr/tree/main/clients/tv-web/apps/tv-webos"
        appId = "com.playarr.tv"
    end if
    clientSectionHeading(1360, "01", brand + " Developer Mode", title)
    pgLabel(m.pageBody, 580, 1438, 840, 78, installDescription, 13, 400, "inkSoft", { wrap: true, maxLines: 4 })
    if isWebOS
        clientInstallStep(540, 1530, "01", "Enable Developer Mode", "Install Developer Mode from the LG Content Store, sign in with your LG developer account, enable Dev Mode Status and let the TV restart. Reopen the app, select Key Server and use EXTEND before the remaining session expires.")
        clientInstallStep(970, 1530, "02", "Get the Playarr IPK", "Try the package download above. If no release IPK has been published, install Node.js, clone Playarr, install the official webOS CLI and build the package locally.")
        clientCommandBlock(540, 1732, 860, 142, "BUILD THE IPK FROM SOURCE", "git clone https://github.com/ThomasMcFarlane/playarr.git" + Chr(10) + "cd playarr/clients/tv-web" + Chr(10) + "npm install -g pnpm@11.13.0" + Chr(10) + "pnpm install --frozen-lockfile" + Chr(10) + "npm install -g @webos-tools/cli" + Chr(10) + "pnpm --filter @playarr-tv/app-webos run package:ipk")
        clientInstallStep(540, 1890, "03", "Connect the TV", "Run the device setup, choose add and name the target playarr-tv. Enter the TV's IP address, port 9922 and user prisoner without a password. With Key Server still enabled, fetch the key and enter the six-character passphrase shown on the TV.")
        clientCommandBlock(540, 2092, 860, 90, "CONNECT AND FETCH THE KEY", "ares-setup-device --add playarr-tv -i ""host=<TV-IP>"" -i ""port=9922"" -i ""username=prisoner""" + Chr(10) + "ares-novacom --device playarr-tv --getkey" + Chr(10) + "ares-device --system-info --device playarr-tv")
        clientInstallStep(540, 2198, "04", "Install and launch", "Run the commands from the tv-web directory for a locally built IPK. If you downloaded playarr-webos.ipk instead, substitute that file's path. When Playarr opens, scan its link code and choose your Playarr Server and household profile in Playarr.")
        clientCommandBlock(540, 2400, 860, 72, "INSTALL AND LAUNCH", "ares-install --device playarr-tv apps/tv-webos/out/com.playarr.tv_*_all.ipk" + Chr(10) + "ares-launch --device playarr-tv com.playarr.tv")
        centeredClientButton(2488, "Open LG's official Developer Mode guide", officialUrl, "secondary")
        drawClientPanel(580, 2552, 760, 150, true)
        pgLabel(m.pageBody, 610, 2570, 700, 22, "BEFORE YOU INSTALL", 10, 800, "brandInk")
        pgLabel(m.pageBody, 610, 2600, 700, 88, "Playarr launches as com.playarr.tv. LG removes Developer Mode apps when the session expires, so keep the TV online and use EXTEND before the timer reaches zero. Treat this build as a developer preview until playback, remote, suspend and resume are validated on representative hardware.", 13, 400, "inkSoft", { wrap: true, maxLines: 5 })
        m.clientsContentBottom = 2720
    else
        clientInstallStep(540, 1530, "01", "Install the TV SDK and create a certificate", "Install Tizen Studio, then add the Samsung TV Extension, Samsung Certificate Extension and Web CLI in Package Manager. Create and activate a Samsung certificate profile; Tizen will not install an unsigned widget.")
        clientInstallStep(970, 1530, "02", "Enable Developer Mode", "On the TV open Apps, then App Settings, and enter 12345. Turn Developer Mode on, enter the computer's local IP address, confirm and reboot the TV. Keep both devices on the same network.")
        clientInstallStep(540, 1732, "03", "Build and sign the WGT", "Try the signed package download above first. If it is unavailable or its signature is not valid for your TV, build Playarr and package the dist directory with the exact active certificate profile name from Tizen Studio.")
        clientCommandBlock(540, 1934, 860, 112, "BUILD AND SIGN THE WIDGET", "git clone https://github.com/ThomasMcFarlane/playarr.git" + Chr(10) + "cd playarr/clients/tv-web" + Chr(10) + "npm install -g pnpm@11.13.0" + Chr(10) + "pnpm install --frozen-lockfile" + Chr(10) + "pnpm --filter @playarr-tv/app-tizen... run build" + Chr(10) + "tizen package -t wgt -s <certificate-profile> -- apps/tv-tizen/dist")
        clientInstallStep(540, 2058, "04", "Connect, install and launch", "Connect with SDB. In Tizen Studio Device Manager, right-click the connected TV and choose Permit to install applications. Use tizen list tv to find the CLI target name, then substitute the generated WGT filename, package directory and target name. Launch Playarr with its fixed application ID, scan its link code and choose your Playarr Server and household profile in Playarr.")
        clientCommandBlock(540, 2258, 860, 112, "CONNECT, INSTALL AND LAUNCH", "sdb connect <TV-IP>" + Chr(10) + "sdb devices" + Chr(10) + "tizen list tv" + Chr(10) + "tizen install -n <generated-package>.wgt -t <target-name> -- apps/tv-tizen/dist" + Chr(10) + "tizen run -p StrmarrTV1.Playarr Server -t <target-name>")
        centeredClientButton(2382, "Open Samsung's official TV device guide", officialUrl, "secondary")
        drawClientPanel(580, 2446, 760, 130, true)
        pgLabel(m.pageBody, 610, 2464, 700, 92, "The WGT must stay signed and unchanged. Tizen rejects unsigned or modified packages, and the certificate profile must permit the target TV. Playarr launches as StrmarrTV1.Playarr Server after installation. Treat this build as a developer preview until remote and AVPlay behaviour are validated on a supported real TV.", 13, 400, "inkSoft", { wrap: true, maxLines: 5 })
        m.clientsContentBottom = 2590
    end if
end sub

sub renderServerClientGuide()
    requirementsY = 1709
    drawClientPanel(500, requirementsY, 920, 610)
    serverSectionHeading(requirementsY, "01", "Before you install", "System requirements")
    clientInstallStep(540, 1874, "01", "64-bit Linux", "x86-64 or ARM64. Docker is optional; the container image is built for both architectures. The server stores its SQLite database and artwork cache in a writable data directory, so it needs persistent storage.")
    clientInstallStep(970, 1874, "02", "ffmpeg and ffprobe", "Required for thumbnails, track probing and on-demand transcoding. The Docker image includes them. On systemd or Kubernetes installs without that image, install ffmpeg (which provides ffprobe) on the host and make sure both are on the server's PATH.")
    clientInstallStep(540, 2076, "03", "Your media apps", "Playarr Server reads from the library sources that you already run. Register each one through the server's admin API after it starts.")
    clientInstallStep(970, 2076, "04", "Network port 8484", "The API listens on TCP 8484, plain HTTP by default. Clients on the same network can connect to it directly. Metrics are on 9090 and should stay on your private network.")

    installY = 2361
    drawClientPanel(500, installY, 920, 1330)
    serverSectionHeading(installY, "02", "Supported install methods", "Choose one")
    pgLabel(m.pageBody, 598, 2506, 720, 48, "Pick one. Each method runs the same single all-in-one server process. The Docker commands pull the public image; the other methods use the downloaded tarball or your own chart values.", 13, 400, "inkSoft", { wrap: true, maxLines: 2 })
    clientInstallStep(540, 2594, "01", "Docker", "Pulls the multi-arch image, ffmpeg included, and starts one container with SQLite state in a named volume. The generated PLAYARR_JWT_SECRET keeps sessions across restarts; save it if you recreate the container.")
    clientInstallStep(970, 2594, "02", "Docker Compose", "The same image as a compose file. Replace the secret with a long random string, then start it and open port 8484.")
    clientCommandBlock(540, 2796, 860, 120, "DOCKER", "docker pull ghcr.io/playarrapp/playarr:latest" + Chr(10) + "docker run -d --name playarr --restart unless-stopped -p 8484:8484 -v playarr-data:/data -e DATABASE_URL=sqlite:///data/playarr.db -e PLAYARR_JWT_SECRET=""$(openssl rand -hex 32)"" ghcr.io/playarrapp/playarr:latest" + Chr(10) + "curl http://localhost:8484/healthz")
    clientCommandBlock(540, 2926, 860, 248, "DOCKER COMPOSE", "services:" + Chr(10) + "  playarr:" + Chr(10) + "    image: ghcr.io/playarrapp/playarr:latest" + Chr(10) + "    container_name: playarr" + Chr(10) + "    restart: unless-stopped" + Chr(10) + "    ports:" + Chr(10) + "      - ""8484:8484""" + Chr(10) + "    environment:" + Chr(10) + "      DATABASE_URL: sqlite:///data/playarr.db" + Chr(10) + "      PLAYARR_JWT_SECRET: change-me-to-a-long-random-string" + Chr(10) + "    volumes:" + Chr(10) + "      - playarr-data:/data" + Chr(10) + "volumes:" + Chr(10) + "  playarr-data:" + Chr(10) + "docker compose up -d")
    clientInstallStep(540, 3189, "03", "systemd on a Linux host", "Unpack the tarball, then install.sh installs the playarr-server binary, the Admin UI, an unprivileged playarr user and the unit files. It does not enable or start anything until you do. Set DATABASE_URL in the env file first, for example sqlite:///var/lib/playarr/playarr.db.")
    clientInstallStep(970, 3189, "04", "Kubernetes (Helm chart)", "The playarr-standalone chart runs one Pod with a Recreate strategy for a single SQLite-backed server. Point it at the public image, an existing Secret and persistent storage. The chart never creates Secrets and has no migration or deletion hooks. Render and review it before applying.")
    clientCommandBlock(540, 3391, 860, 142, "SYSTEMD", "tar -xzf playarr-server-linux-amd64.tar.gz" + Chr(10) + "cd playarr-server-*-linux-amd64" + Chr(10) + "sudo ./systemd/install.sh" + Chr(10) + "sudoedit /etc/playarr/playarr.env" + Chr(10) + "sudo systemctl enable --now playarr.service" + Chr(10) + "journalctl -u playarr.service -f")
    clientCommandBlock(540, 3541, 860, 90, "KUBERNETES HELM", "helm template playarr infra/kubernetes/helm/playarr-standalone --values my-values.yaml")

    connectY = 3733
    drawClientPanel(500, connectY, 920, 480)
    serverSectionHeading(connectY, "03", "Connect your clients", "HTTPS and the playarr.app relay")
    pgLabel(m.pageBody, 598, 3888, 720, 62, "Native apps can connect to the server's address on your network. The hosted web client at playarr.app is served over HTTPS, so it needs a browser-trusted certificate for the server. Bring your own, or use the optional relay.", 13, 400, "inkSoft", { wrap: true, maxLines: 3 })
    pgLabel(m.pageBody, 550, 3985, 840, 26, "OPTIONAL RELAY (OFF BY DEFAULT)", 10, 800, "brandInk")
    pgLabel(m.pageBody, 550, 4019, 840, 92, "For a server with a public IPv4 address and TCP 8484 reachable from the internet. The server registers with playarr.app, which publishes a DNS-only name such as v4-203-0-113-10.relay.playarr.app pointing at your address. The server then obtains its own Let's Encrypt certificate over DNS-01, so port 80 is not needed. For a short period after start, typically under two minutes, the API is plain HTTP; it then switches to HTTPS on the same port.", 13, 400, "inkSoft", { wrap: true, maxLines: 5 })
    clientCommandBlock(550, 4121, 840, 84, "RELAY ENVIRONMENT", "PLAYARR_RELAY_REGISTER=true" + Chr(10) + "PLAYARR_ACME_CHALLENGE=relay-dns-01" + Chr(10) + "PLAYARR_ACME_DOMAIN=v4-<A>-<B>-<C>-<D>.relay.playarr.app" + Chr(10) + "PLAYARR_ACME_ACCEPT_TERMS=true")
    privacyY = 4243
    drawClientPanel(500, privacyY, 920, 270, true)
    pgLabel(m.pageBody, 580, privacyY + 32, 760, 16, "WHAT THE RELAY SHARES", 10, 800, "brandInk", { horizAlign: "center" })
    pgTrackedText(m.pageBody, 560, privacyY + 42, 800, "Your address, not your media.", 59, 500, -3.54, "ink", false, "center", 1, 59)
    pgLabel(m.pageBody, 580, privacyY + 119, 760, 128, "Enabling the relay sends your public IPv4 address and a key fingerprint to playarr.app, and the name is public DNS data. No streaming or API traffic passes through Cloudflare. Registration proves control of the address, not who owns the server. Leave it off if you would rather use your own certificate and name.", 13, 400, "inkSoft", { horizAlign: "center", wrap: true, maxLines: 5 })
end sub

sub leaveClientsToProfiles()
    m.pageScrollY = 0
    m.navDockMode = false
    m.clientActiveId = ""
    showOnly("profiles")
    m.top.screenState = "profiles"
    if m.profilesClientsHit <> invalid then m.profilesClientsHit.SetFocus(true)
    updateProfileActionsLayout()
    applyProfilesChromeFocus()
end sub

sub leaveClientDetailsToClientList()
    m.clientGuideOpen = false
    showOnly("page")
    renderClientsIndex()
    index = clientsIndexOf(m.clientActiveId)
    if index < 0 then index = 0
    m.pageFocusIdx = 3 + index
    pageFocusRender()
    m.top.SetFocus(true)
end sub

sub focusClientsHeader(action as String)
    if m.pageKind <> "clients" then return
    for i = 0 to m.pageItems.Count() - 1
        if m.pageItems[i].action = action
            m.pageFocusIdx = i
            pageFocusRender()
            return
        end if
    end for
end sub

' ---------------------------------------------------------------------------
' Release calendar

function calendarMonthName(month as Integer, short as Boolean) as String
    names = ["January", "February", "March", "April", "May", "June", "July", "August", "September", "October", "November", "December"]
    name = names[month - 1]
    if short then return Left(name, 3)
    return name
end function

function calendarDateString(dt as Object) as String
    return dt.ToISOString().Left(10)
end function

function calendarToday() as Object
    return ParityNowLocal()
end function

' Now in the device's local time; under a parity clock pin (global parityNowSeconds) the frozen instant, read as UTC.
function ParityNowLocal() as Object
    dt = CreateObject("roDateTime")
    if m.global.parityNowSeconds <> invalid and m.global.parityNowSeconds > 0
        dt.FromSeconds(m.global.parityNowSeconds)
    else
        dt.ToLocalTime()
    end if
    return dt
end function

sub ParityToLocal(dt as Object)
    if m.global.parityNowSeconds = invalid or m.global.parityNowSeconds = 0 then dt.ToLocalTime()
end sub

sub calendarEnsureRange()
    if m.calendarView = invalid then m.calendarView = "month"
    if m.calendarAnchor = invalid then m.calendarAnchor = calendarTodayString()
end sub

' Dates are "YYYY-MM-DD" strings in UTC midnight arithmetic, so no time zone can shift a day.
function calendarTodayString() as String
    dt = calendarToday()
    return dt.GetYear().ToStr() + "-" + calendarTwo(dt.GetMonth()) + "-" + calendarTwo(dt.GetDayOfMonth())
end function

function calDate(day as String) as Object
    dt = CreateObject("roDateTime")
    dt.FromISO8601String(day + "T00:00:00Z")
    return dt
end function

function calAddDays(day as String, n as Integer) as String
    dt = calDate(day)
    dt.FromSeconds(dt.AsSeconds() + n * 86400)
    return dt.ToISOString().Left(10)
end function

' 0 = Monday ... 6 = Sunday.
function calWeekday(day as String) as Integer
    return (calDate(day).GetDayOfWeek() + 6) mod 7
end function

function calAddMonths(day as String, n as Integer) as String
    total = Val(day.Left(4)) * 12 + (Val(Mid(day, 6, 2)) - 1) + n
    return Int(total / 12).ToStr() + "-" + calendarTwo((total mod 12) + 1) + "-01"
end function

' First and last visible day of the current view (month: whole Monday-based weeks; week: Monday to Sunday; agenda: 30 days).
function calendarViewRange() as Object
    calendarEnsureRange()
    anchor = m.calendarAnchor
    if m.calendarView = "month"
        first = anchor.Left(8) + "01"
        gridStart = calAddDays(first, -calWeekday(first))
        monthEnd = calAddDays(calAddMonths(first, 1), -1)
        gridEnd = calAddDays(monthEnd, 6 - calWeekday(monthEnd))
        return { start: gridStart, finish: gridEnd, first: first }
    else if m.calendarView = "week"
        monday = calAddDays(anchor, -calWeekday(anchor))
        return { start: monday, finish: calAddDays(monday, 6), first: monday }
    end if
    return { start: anchor, finish: calAddDays(anchor, 29), first: anchor }
end function

sub loadCalendar()
    r = calendarViewRange()
    path = "/api/v1/calendar?start=" + r.start + "&end=" + r.finish
    if m.calendarKinds.Count() > 0 then path = path + "&kind=" + joinStrings(m.calendarKinds, ",")
    m.pageStatus = "loading"
    m.pageData = invalid
    sendApi("calendar", "GET", path, invalid, true)
end sub

function calendarShortDay(day as String) as String
    return Val(Mid(day, 9, 2)).ToStr() + " " + calendarMonthName(Val(Mid(day, 6, 2)), true)
end function

function calendarRangeLabel() as String
    r = calendarViewRange()
    if m.calendarView = "month" then return calendarMonthName(Val(Mid(r.first, 6, 2)), true) + " " + r.first.Left(4)
    if m.calendarView = "week" then return Val(Mid(r.start, 9, 2)).ToStr() + " – " + calendarShortDay(r.finish)
    return calendarShortDay(r.start) + " – " + calendarShortDay(r.finish)
end function

' Web releaseInstant: a release has a time of day unless it is missing or exactly midnight UTC (a date-only release).
function calendarHasTime(entry as Object) as Boolean
    if entry.release_at = invalid or entry.release_at = "" then return false
    dt = CreateObject("roDateTime")
    dt.FromISO8601String(entry.release_at)
    return dt.AsSeconds() mod 86400 <> 0
end function

' Web entryLocalDay: the local day of a timed release, else the entry's own date.
function calendarEntryLocalDay(entry as Object) as String
    if calendarHasTime(entry)
        dt = calendarEntryDate(entry)
        return dt.GetYear().ToStr() + "-" + calendarTwo(dt.GetMonth()) + "-" + calendarTwo(dt.GetDayOfMonth())
    end if
    return JsonString(entry.date)
end function

function calendarEntryDate(entry as Object) as Object
    dt = CreateObject("roDateTime")
    if calendarHasTime(entry)
        dt.FromISO8601String(entry.release_at)
        ParityToLocal(dt)
    else if entry.date <> invalid
        dt.FromISO8601String(entry.date + "T00:00:00Z")
    end if
    return dt
end function

' Status text as web shows it: Available, Upcoming (monitored, still to come), Missing (monitored, already due), Not tracked.
function calendarStatusText(entry as Object) as String
    if entry.groupStatus <> invalid then return entry.groupStatus
    if entry.has_file = true then return "Available"
    if entry.monitored <> true then return "Not tracked"
    if calendarEntryLocalDay(entry) <= calendarTodayString() then return "Missing"
    return "Upcoming"
end function

' Web entryAvailable: a file we have, and when the server listed actions an enabled play or resume (the viewer can play it).
function calendarEntryAvailable(entry as Object) as Boolean
    if entry.has_file <> true then return false
    if entry.actions = invalid or entry.actions.Count() = 0 then return true
    for each a in entry.actions
        if (a.action = "play" or a.action = "resume") and a.enabled = true then return true
    end for
    return false
end function

' Availability of what a card shows: a series group is available only when every folded episode is.
function calendarItemAvailable(entry as Object) as Boolean
    if entry.groupAvail <> invalid then return entry.groupAvail
    return calendarEntryAvailable(entry)
end function

' Web groupSeriesEpisodes: episodes of one series on the same day and air time fold into one item (the first episode stands for
' the group; groupCount, groupCodes, groupAvail and groupStatus describe it). Pass the entries of one list; order is kept.
function calendarGroupEntries(list as Object) as Object
    buckets = {}
    order = []
    for each e in list
        e.groupCount = 1
        e.groupCodes = invalid
        e.groupAvail = invalid
        e.groupStatus = invalid
        key = "single:" + JsonString(e.id)
        if e.media_kind = "episode" and e.season_number <> invalid and e.episode_number <> invalid
            slot = "all-day"
            if calendarHasTime(e) then slot = calendarTime(calendarEntryDate(e))
            who = JsonString(e.title)
            if e.work_id <> invalid then who = JsonString(e.work_id)
            key = "series:" + who + ":" + calendarEntryLocalDay(e) + ":" + slot
        end if
        if buckets[key] = invalid
            buckets[key] = []
            order.Push(key)
        end if
        buckets[key].Push(e)
    end for
    items = []
    for each key in order
        members = buckets[key]
        if members.Count() > 1
            for each e in members
                e.groupSort = Right("0000" + e.season_number.ToStr(), 4) + Right("0000" + e.episode_number.ToStr(), 4)
            end for
            members.SortBy("groupSort")
            n = members.Count()
            parts = []
            avail = true
            rank = 0
            worst = "Available"
            i = 0
            while i < n
                j = i
                while j + 1 < n
                    nxt = members[j + 1]
                    if nxt.season_number <> members[i].season_number or nxt.episode_number <> members[j].episode_number + 1 then exit while
                    j = j + 1
                end while
                label = ""
                if i = 0
                    label = "S" + calendarTwo(members[i].season_number)
                else if members[i - 1].season_number <> members[i].season_number
                    label = "S" + calendarTwo(members[i].season_number)
                end if
                label = label + "E" + calendarTwo(members[i].episode_number)
                if j > i then label = label + "–E" + calendarTwo(members[j].episode_number)
                parts.Push(label)
                i = j + 1
            end while
            for each e in members
                if not calendarEntryAvailable(e) then avail = false
                st = calendarStatusText(e)
                r = 0
                if st = "Missing" then r = 3
                if st = "Upcoming" then r = 2
                if st = "Not tracked" then r = 1
                if r > rank
                    rank = r
                    worst = st
                end if
            end for
            rep = members[0]
            rep.groupCount = n
            rep.groupCodes = parts.Join(", ")
            rep.groupAvail = avail
            rep.groupStatus = worst
            items.Push(rep)
        else
            items.Push(members[0])
        end if
    end for
    return items
end function

function calendarTwo(value as Integer) as String
    if value < 10 then return "0" + value.ToStr()
    return value.ToStr()
end function

' "All day" when the release has no time of day (web), else HH:MM.
function calendarTimeText(entry as Object) as String
    if not calendarHasTime(entry) then return "All day"
    return calendarTime(calendarEntryDate(entry))
end function

' Web order within a day: releases without a time first, then by time.
function calendarDayList(list as Object) as Object
    allDay = []
    timed = []
    for each e in list
        if calendarHasTime(e) then timed.Push(e) else allDay.Push(e)
    end for
    timed.SortBy("release_at")
    for each e in timed
        allDay.Push(e)
    end for
    return allDay
end function

' Meta row of a calendar entry (web .calendar-entry-meta): time, release type, kind, then the status chip. Returns the end x.
function calendarMetaRow(parent as Object, x as Float, y as Float, entry as Object) as Float
    cx = x
    last = x
    for each part in [calendarTimeText(entry), calendarReleaseLabel(entry), calendarKindLabel(entry)]
        l = pgLabel(parent, cx, y, 0, 18, part, 12.8, 400, "inkMuted")
        last = cx + l.textWidth
        cx = last + 12
    end for
    return last
end function

' The web release card (week and agenda): availability edge, face, art, title, subtitle, meta row and status pill, at the web's numbers.
' Returns the card height. Marks carry the web element names for the layout export.
function calendarCard(parent as Object, x as Float, y as Float, w as Float, entry as Object, selected as Boolean) as Float
    hasSub = calendarEntrySubtitle(entry) <> ""
    ch = 106.9
    titleY = 10.0
    metaY = 71.4
    if not hasSub
        ch = 78.0
        titleY = 11.1
        metaY = 41.3
    end if
    role = "inkMuted"
    if calendarItemAvailable(entry) then role = "success"
    pgRound(parent, x, y, w, ch, 12, role)
    pgTag(pgRound(parent, x + 4, y, w - 4, ch, 12, "surfaceStrong"), "fill", 12)
    pgRound(parent, x, y, w, ch, 12, "line", -1, true)
    if selected then pgRound(parent, x, y, w, ch, 12, "ink", 56, true)
    artY = y + (ch - 60) / 2
    pgRound(parent, x + 16, artY, 40, 60, 6, "surfaceSoft")
    artPoster = pgArtwork(parent, x + 16, artY, 40, 60, calendarArtworkUrl(entry))
    artPoster.id = "a11y|image|0|"
    status = calendarStatusText(entry)
    full = entry.title
    if hasSub then full = full + " " + calendarEntrySubtitle(entry)
    full = full + " " + calendarTimeText(entry) + " " + calendarReleaseLabel(entry) + " " + calendarKindLabel(entry) + " " + status
    pgHit(parent, "button", full, x, y, w, ch, 12)
    pgLabel(parent, x + 70.4, y + titleY, w - 90, 26, entry.title, 19.2, 640, "ink", { maxLines: 1 })
    if hasSub then pgLabel(parent, x + 70.4, y + 41.2, w - 90, 26, calendarEntrySubtitle(entry), 19.2, 400, "inkSoft", { maxLines: 1 })
    endX = calendarMetaRow(parent, x + 70.4, y + metaY, entry)
    calendarBadge(parent, endX + 12 + 11.4, y + metaY + 2.9, status, 11.4)
    pgFocusable(x, y, w, ch, 12, "entry", entry.id, true)
    return ch
end function

function calendarTime(dt as Object) as String
    return calendarTwo(dt.GetHours()) + ":" + calendarTwo(dt.GetMinutes())
end function

function calendarDayHeading(dt as Object, withYear as Boolean) as String
    text = dt.GetWeekday() + " " + dt.GetDayOfMonth().ToStr() + " " + calendarMonthName(dt.GetMonth(), false)
    if withYear then text = dt.GetWeekday() + ", " + dt.GetDayOfMonth().ToStr() + " " + calendarMonthName(dt.GetMonth(), false) + " " + dt.GetYear().ToStr()
    return text
end function

function calendarEntrySubtitle(entry as Object) as String
    if entry.groupCount <> invalid and entry.groupCount > 1 then return entry.groupCount.ToStr() + " episodes · " + entry.groupCodes
    text = ""
    if entry.season_number <> invalid and entry.episode_number <> invalid
        text = "S" + calendarTwo(entry.season_number) + "E" + calendarTwo(entry.episode_number)
    end if
    if entry.subtitle <> invalid and entry.subtitle <> ""
        if text <> "" then text = text + " · "
        text = text + entry.subtitle
    end if
    return text
end function

function calendarKindLabel(entry as Object) as String
    if entry.media_kind = "episode" then return "Episodes"
    if entry.media_kind = "movie" then return "Movies"
    if entry.media_kind = "album" then return "Albums"
    return "Books"
end function

function calendarReleaseLabel(entry as Object) as String
    t = entry.release_type
    if t = "air" then return "Airs"
    if t = "cinema" then return "In cinemas"
    if t = "digital" then return "Digital release"
    if t = "physical" then return "Physical release"
    return "Release"
end function

' Redraws the calendar and keeps focus on the control the viewer just used (the range switcher, Previous, Today, Next), or on the
' view's own default (today's cell, the first card) when the data arrives.
sub renderCalendar()
    renderCalendarBody()
    wanted = m.calendarFocusAction
    if wanted <> invalid and wanted <> ""
        for i = 0 to m.pageItems.Count() - 1
            if m.pageItems[i].action = wanted then m.pageFocusIdx = i
        end for
    else if m.calendarView <> "month" and m.calendarPlaceFirst = true
        for i = 0 to m.pageItems.Count() - 1
            if m.pageItems[i].action = "calToday"
                m.pageFocusIdx = i
                exit for
            end if
        end for
    end if
    if m.pageFocusIdx >= m.pageItems.Count() then m.pageFocusIdx = 0
end sub

sub renderCalendarBody()
    calendarEnsureRange()
    panelX = 0
    if m.calendarView = "agenda" then panelX = 729.6
    pageBegin("Calendar", panelX)
    if m.artTelemetryEnabled = true
        m.calendarArtPosters = []
        m.calendarArtPosterIndex = 0
        m.calendarArtVisibleSlots = {}
        m.calendarArtPosterOverflow = false
    end if
    ' Controls on the right of the header row (web: the range switcher, Previous, Today, Next). A web ghost button reports its text box.
    pgCalendarCircle(1793.2, "Next", "arrow-right.png", 1810.8, "calNext")
    pgCalendarPill(1695.1, "Today", "calToday")
    pgCalendarCircle(1629.3, "Previous", "arrow-left.png", 1647, "calPrev")
    rangeText = calendarRangeLabel()
    rangeW = PlayarrTextWidth(rangeText, 14.72, 720, 0)
    pgCalendarPill(1613.56 - rangeW - 41.2, rangeText, "calView")
    pgTile(m.pageHead, shellActionX(), shellActionY(0), "Calendar link", "tile-bell.png", "calLink")
    pgTile(m.pageHead, shellActionX(), shellActionY(1), "Filters", "tile-filters.png", "calFilters")

    entries = []
    if m.pageData <> invalid and m.pageData.entries <> invalid then entries = calendarApplyFilters(m.pageData.entries)
    if m.pageStatus = "loading" and entries.Count() = 0
        pgLabel(m.pageBody, 786, 240, 600, 30, "Loading the release calendar…", 14, 400, "inkMuted")
        return
    end if
    if m.pageStatus = "error"
        pgLabel(m.pageBody, 153.6, 240, 1200, 30, m.pageError, 14, 400, "danger")
        return
    end if
    m.calendarArtHasArt = false
    if m.artTelemetryEnabled = true then m.calendarArtHasArt = calendarEntriesHaveArtwork(entries)
    if m.calendarView = "month"
        renderCalendarMonth(entries)
    else if m.calendarView = "week"
        renderCalendarWeek(entries)
        calendarWeekClip()
    else
        renderCalendarAgenda(entries)
    end if
    if m.artTelemetryEnabled = true and m.pageStatus = "ready"
        if m.calendarView = "agenda"
            renderedState = "entries"
            if entries.Count() = 0 then renderedState = "empty"
            parityEmit("calendarContent", "agenda|" + renderedState)
        else if m.calendarView = "month" or m.calendarView = "week"
            parityEmit("calendarContent", m.calendarView + "|ready")
        end if
    end if
end sub

' Calendar header controls at the web's boxes: a 50 px circle (the arrow is a text glyph there) and a 50 px pill whose text box is 20 px tall.
sub pgCalendarCircle(x as Float, name as String, icon as String, glyphX as Float, action as String)
    pgRound(m.pageHead, x, 56.2, 50, 50, 25, "surface")
    pgRound(m.pageHead, x, 56.2, 50, 50, 25, "line", -1, true)
    glyph = "←"
    if name = "Next" then glyph = "→"
    pgGlyph(m.pageHead, glyph, glyphX, 71.11, 14.72, 720, "inkSoft")
    pgFocusable(x, 56.2, 50, 50, 25, action)
    pgMark(m.pageHead, "button", name, x, 56.2, 50, 50, 50)
end sub

sub pgCalendarPill(x as Float, text as String, action as String)
    w = PlayarrTextWidth(text, 14.72, 720, 0) + 41.2
    pgTag(pgRound(m.pageHead, x, 56.2, w, 50, 25, "surface"), "button", 0, text)
    pgRound(m.pageHead, x, 56.2, w, 50, 25, "line", -1, true)
    pgLabel(m.pageHead, x + 20.6, 71.1, w - 41.2, 20, text, 14.72, 720, "inkSoft", { horizAlign: "center" })
    pgFocusable(x, 56.2, w, 50, 25, action)
end sub

sub renderCalendarAgenda(entries as Object)
    m.agendaDays = []
    if entries.Count() = 0
        pgLabel(m.pageBody, 153.6, 240, 1200, 30, "No releases in this range.", 19, 400, "inkSoft")
        return
    end if
    entries = calendarGroupEntries(entries)
    selected = invalid
    if m.calendarSelected = invalid then m.calendarSelected = ""
    for each entry in entries
        if entry.id = m.calendarSelected then selected = entry
    end for
    if selected = invalid
        selected = entries[0]
        m.calendarSelected = selected.id
    end if

    r = calendarViewRange()
    agendaStatus = calendarWeekStatus(r)
    ' Left: the selected entry's sheet (web agenda stage: kicker, 69 px title, meta line, status pill, overview, buttons).
    dt = calendarEntryDate(selected)
    pgTrackedText(m.pageHead, 153.6, 264.2, 0, UCase(calendarKindLabel(selected) + " · " + calendarReleaseLabel(selected)), 12.29, 860, 0.08 * 12.29, "brandInk", true)
    stageTitle = CreateObject("roSGNode", "TrackedText")
    stageTitle.translation = [153.6, 292.5]
    stageTitle.spec = { text: selected.title, size: 69.12, weight: 560, tracking: -0.072 * 69.12, role: "ink", width: 373.2, lineHeight: 62.208, maxLines: 3, balance: true, aria: "text" }
    m.pageHead.AppendChild(stageTitle)
    titleLines = stageTitle.lineCount
    if titleLines < 1 then titleLines = 1
    metaY = 307.5 + 62.208 * titleLines + 27
    sub1 = pgLabel(m.pageHead, 153.6, metaY, 0, 18, calendarEntrySubtitle(selected), 13.06, 600, "heroSoft")
    pgLabel(m.pageHead, 153.6 + sub1.textWidth + 12.8, metaY, 0, 18, calendarDayHeading(dt, true) + " at " + calendarTime(dt), 13.06, 600, "heroSoft")
    calendarBadge(m.pageHead, 153.6 + 11.4, metaY + 39.8, calendarStatusText(selected), 11.4)
    overview = JsonString(selected.overview)
    if overview = "" then overview = "No synopsis available."
    pgLabel(m.pageHead, 153.6, metaY + 86, 336, 20, overview, 13.82, 600, "heroSoft", { wrap: true, maxLines: 4 })
    btnY = metaY + 130.6
    x = 153.6
    playFile = ""
    openWork = ""
    if selected.actions <> invalid
        for each a in selected.actions
            if a.action = "play" and a.media_file_id <> invalid then playFile = a.media_file_id
            if a.action = "open" and a.work_id <> invalid then openWork = a.work_id
        end for
    end if
    if playFile <> ""
        x = x + calendarButton(x, btnY, "Play", "primary", "calPlay", playFile) + 9.6
    end if
    if openWork <> ""
        label = "Open title"
        if selected.media_kind = "episode" then label = "Open series"
        if selected.media_kind = "movie" then label = "Open movie"
        openStyle = "secondary"
        if playFile = "" then openStyle = "primary"
        x = x + calendarButton(x, btnY, label, openStyle, "calOpen", openWork) + 9.6
    end if
    calendarButton(x, btnY, "+ Add to watchlist", "secondary", "calWatch", selected)

    ' Right: the agenda, grouped by day; within a day the releases without a time come first, then by time (web order).
    for each e in entries
        key = "1" + JsonString(e.release_at)
        if not calendarHasTime(e) then key = "0"
        e.sortKey = JsonString(e.date) + key
    end for
    entries.SortBy("sortKey")
    ' Web's list panel: a pinned 44 px day heading at y 162 (with the TODAY tag), 32 px, then the cards; days sit 32 px apart.
    ay = 162.0
    lastDay = ""
    today = calendarTodayString()
    m.agendaDays = []
    ' The list scrolls under the header band (web: the panel clips at its top); the cover sits first in pageHead, below the header controls.
    cover = CreateObject("roSGNode", "Rectangle")
    cover.translation = [775, 0]
    cover.width = 1060
    cover.height = 162
    cover.color = ThemeColor("surface")
    ThemeSetRole(cover, "surface")
    m.pageHead.InsertChild(cover, 0)
    ' The panel's wash over the cover, so the cover does not show as a darker box.
    wash = pgTint(m.pageHead, cover.translation[0], cover.translation[1], cover.width, cover.height, "panel")
    m.pageHead.RemoveChild(wash)
    m.pageHead.InsertChild(wash, 1)
    for each entry in entries
        edt = calendarEntryDate(entry)
        day = entry.date
        if day <> lastDay
            if lastDay <> ""
                m.agendaDays.Peek().endY = ay - 14.6
                ay = ay + 17.4
            end if
            ' The heading is pinned (web: sticky), so it lives in pageHead and calendarAgendaPin() moves it while the list scrolls.
            hg = CreateObject("roSGNode", "Group")
            m.pageHead.AppendChild(hg)
            ' The pinned heading is the web's bg-coloured box; the panel's lighter wash is laid over it as a bitmap.
            pgRect(hg, 775, ay, 1060, 58, "agendaHead")
            pgTint(hg, 775, ay, 1060, 58, "panel")
            headRole = "ink"
            if day = today then headRole = "accent"
            headLabel = pgLabel(hg, 783.4, ay + 9.2, 0, 25, calendarDayHeading(edt, false), 18.4, 640, headRole, { aria: "heading" })
            if day = today
                hx = 783.4 + headLabel.textWidth + 18.5
                pgRound(hg, hx - 9, ay + 10.1, PlayarrTextWidth("TODAY", 11.2, 640, 0.896) + 18, 22, 11, "lineStrong", -1, true)
                tl = pgLabel(hg, hx, ay + 13.6, 0, 15, "TODAY", 11.2, 640, "accent", { tracking: 0.896 })
            end if
            m.agendaDays.Push({ group: hg, y: ay, endY: ay + 44 })
            ay = ay + 76
            lastDay = day
        end if
        ch = calendarCard(m.pageBody, 783.4, ay, 1033.4, entry, entry.id = m.calendarSelected)
        ay = ay + ch + 14.6
    end for
    if m.agendaDays.Count() > 0 then m.agendaDays.Peek().endY = ay - 14.6
end sub

' A web action button at (x, y), 58 px high: the label is a text run 21 px in. Returns the button width.
function calendarButton(x as Float, y as Float, text as String, style as String, action as String, data as Dynamic) as Float
    size = 14.72
    textRole = "inkSoft"
    parts = [text]
    buttonName = text
    if style = "secondary" and Left(text, 2) = "+ "
        parts = ["+", Mid(text, 3)]
        buttonName = Mid(text, 3)
    end if
    w = 42.0
    gap = 9.6
    for i = 0 to parts.Count() - 1
        wt = 720
        if i = 1 then wt = 900
        w = w + PlayarrTextWidth(parts[i], size, wt, 0)
        if i > 0 then w = w + gap
    end for
    if style = "primary"
        pgTag(pgRound(m.pageHead, x, y, w, 58, 29, "accent"), "button", 0, buttonName)
        textRole = "onAccent"
    else
        pgTag(pgRound(m.pageHead, x, y, w, 58, 29, "surface"), "button", 0, buttonName)
        pgRound(m.pageHead, x, y, w, 58, 29, "line", -1, true)
    end if
    tx = x + 21
    for i = 0 to parts.Count() - 1
        wt = 720
        if i = 1 then wt = 900
        pw = PlayarrTextWidth(parts[i], size, wt, 0)
        pgLabel(m.pageHead, tx, y + 19, pw + 4, 20, parts[i], size, wt, textRole)
        tx = tx + pw + gap
    end for
    pgFocusable(x, y, w, 58, 29, action, data)
    return w
end function

' Web's sticky day heading: stays at y 162 while its day scrolls, is pushed up by the next day's heading, and hides once it is clear of the header.
sub calendarAgendaPin()
    if m.agendaDays = invalid or m.calendarView <> "agenda" then return
    oy = m.pageScrollY
    if oy = invalid then oy = 0
    for each d in m.agendaDays
        y = d.y + oy
        if y < 162 then y = 162
        limit = d.endY + oy - 44
        if y > limit then y = limit
        d.group.translation = [0, y - d.y]
        d.group.visible = y > 118
    end for
end sub

' Month grid (web calendar month): Monday-first weeks, up to four chips per day (a dot in the availability colour and the
' title), "+N more" and the day number at the bottom of the cell.
sub renderCalendarMonth(entries as Object)
    r = calendarViewRange()
    days = Int((calDate(r.finish).AsSeconds() - calDate(r.start).AsSeconds()) / 86400) + 1
    rows = Int(days / 7)
    gx = 153.6
    gy = 204.8
    cw = 237.6
    ch = 756.5 / rows
    byDay = {}
    for each entry in entries
        if entry.date <> invalid
            if byDay[entry.date] = invalid then byDay[entry.date] = []
            byDay[entry.date].Push(entry)
        end if
    end for
    ' The web names the grid for assistive tech with a hidden status line, then draws the weekday row.
    names = ["MON", "TUE", "WED", "THU", "FRI", "SAT", "SUN"]
    for c = 0 to 6
        pgLabel(m.pageBody, gx + c * cw, 181.4, cw, 16, names[c], 12, 400, "inkMuted", { horizAlign: "center", tracking: 0.96 })
    end for
    monthOf = Mid(r.first, 6, 2)
    maxChips = 4
    if rows > 5 then maxChips = 3
    today = calendarTodayString()
    todayIdx = 0
    ' Cells of the neighbouring months are filled: .calendar-month-cell.is-outside, surface-soft at 40% (color-mix); the grid lines sit on the cell edges.
    for i = 0 to days - 1
        day = calAddDays(r.start, i)
        x = gx + (i mod 7) * cw
        y = gy + Int(i / 7) * ch
        if Mid(day, 6, 2) <> monthOf then pgRect(m.pageBody, x, y, cw, ch, "surfaceSoft", 102).id = "a11y|container|0|"
    end for
    ' Each day cell is a box with its own 1 px border (web .calendar-month-cell): a bordered container, no corner.
    for i = 0 to days - 1
        ' Edges land on whole pixels, as the web snaps a border: two neighbours show two adjacent 1 px borders.
        bx0 = Int(gx + (i mod 7) * cw + 0.5)
        bx1 = Int(gx + ((i mod 7) + 1) * cw + 0.5)
        by0 = Int(gy + Int(i / 7) * ch + 0.5)
        by1 = Int(gy + (Int(i / 7) + 1) * ch + 0.5)
        cellBox = pgOutlineBox(m.pageBody, bx0, by0, bx1 - bx0, by1 - by0, "line")
        cellBox.id = "a11y|container|0|"
    end for
    firstStop = m.pageItems.Count()
    weekdays = ["Monday", "Tuesday", "Wednesday", "Thursday", "Friday", "Saturday", "Sunday"]
    for i = 0 to days - 1
        day = calAddDays(r.start, i)
        x = gx + (i mod 7) * cw
        y = gy + Int(i / 7) * ch
        list = byDay[day]
        ' One chip per title ("Title · 2×" when it airs more than once that day), as web groups them.
        chips = []
        index = {}
        if list <> invalid
            for each e in list
                if index[e.title] = invalid
                    index[e.title] = chips.Count()
                    chips.Push({ title: e.title, count: 0, have: true, status: calendarStatusText(e) })
                end if
                chip = chips[index[e.title]]
                chip.count = chip.count + 1
                if not calendarEntryAvailable(e) then chip.have = false
            end for
        end if
        n = chips.Count()
        shown = n
        if shown > maxChips then shown = maxChips
        dt = calDate(day)
        for k = 0 to shown - 1
            text = chips[k].title
            if chips[k].count > 1 then text = text + " · " + chips[k].count.ToStr() + "×"
            cy = y + 1.8 + k * 25.4
            dotRole = "brand"
            if chips[k].status = "Available" then dotRole = "success"
            if chips[k].status = "Missing" then dotRole = "danger"
            pgRound(m.pageBody, x + 11.4, cy + 17.6, 8.8, 8.8, 4.4, dotRole)
            pgMark(m.pageBody, "container", "", x + 11.4, cy + 17.6, 8.8, 8.8, 50)
            ' The chip is a control: web names it "Title, Status, Weekday D Month" and it is 226 x 44 (a later chip is cut by the next one).
            chipH = 44.0
            if k < shown - 1 then chipH = 25.4
            chipName = chips[k].title + ", " + chips[k].status + ", " + weekdays[calWeekday(day)] + " " + Val(Mid(day, 9, 2)).ToStr() + " " + calendarMonthName(Val(Mid(day, 6, 2)), false)
            pgHit(m.pageBody, "button", chipName, x + 5.8, cy, 226, chipH, 0)
            if k = 0 and day = today then todayIdx = m.pageItems.Count()
            pgFocusable(x + 5.8, cy, 226, chipH, 6, "cell", day)
            pgLabel(m.pageBody, x + 27.4, cy + 12.5, cw - 38, 17, text, 12.48, 400, "ink", { maxLines: 1 })
        end for
        numRole = "ink"
        if Mid(day, 6, 2) <> monthOf then numRole = "inkMuted"
        pgLabel(m.pageBody, x + 8.8, y + 117.9, 60, 18, Val(Mid(day, 9, 2)).ToStr(), 12.8, 640, numRole)
        if n > shown then pgLabel(m.pageBody, x + 60, y + ch - 24, cw - 70, 16, "+" + (n - shown).ToStr() + " more", 11, 600, "inkMuted", { horizAlign: "right" })
        ' A day with chips is reached through its chips; an empty day keeps the whole-cell stop that opens it in the agenda.
        if shown = 0
            if day = today then todayIdx = m.pageItems.Count()
            pgHit(m.pageBody, "button", weekdays[calWeekday(day)] + " " + Val(Mid(day, 9, 2)).ToStr() + " " + calendarMonthName(Val(Mid(day, 6, 2)), false), x + 1, y + 1, cw - 1, ch - 1, 0)
            pgFocusable(x + 1, y + 1, cw - 1, ch - 1, 6, "cell", day)
        end if
    end for
    m.pageFocusIdx = firstStop
    if todayIdx > 0 then m.pageFocusIdx = todayIdx
end sub

function calendarWeekStatus(r as Object) as String
    a = Val(Mid(r.start, 9, 2)).ToStr() + " " + calendarMonthName(Val(Mid(r.start, 6, 2)), true)
    b = Val(Mid(r.finish, 9, 2)).ToStr() + " " + calendarMonthName(Val(Mid(r.finish, 6, 2)), true)
    return a + " – " + b + " " + r.finish.Left(4)
end function

function calendarRangeLabelLong(r as Object) as String
    return calendarMonthName(Val(Mid(r.first, 6, 2)), false) + " " + r.first.Left(4)
end function

' Week view (web calendar week): one column per day, a card per release with the availability colour on its left edge.
' Web's week list is a scroll area that ends at y 937 with a fade (the page bottom margin); content below it is clipped, not drawn.
sub calendarWeekClip()
    pgRect(m.pageHead, 140, 937, 1780, 143, "surface")
    fade = CreateObject("roSGNode", "Poster")
    fade.uri = "pkg:/images/edge-fade-b.png"
    fade.translation = [140, 881]
    fade.width = 1780
    fade.height = 56
    fade.blendColor = ThemeColor("surface")
    ThemeSetRole(fade, "surface")
    m.pageHead.AppendChild(fade)
end sub

sub renderCalendarWeek(entries as Object)
    r = calendarViewRange()
    ' Web's week list ends at the action column (x 1817): the fourth day column is cut there, not drawn under the tiles.
    cover = CreateObject("roSGNode", "Rectangle")
    cover.translation = [1817, 120]
    cover.width = 103
    cover.height = 960
    cover.color = ThemeColor("surface")
    ThemeSetRole(cover, "surface")
    m.pageHead.InsertChild(cover, 0)
    ' The panel's wash over the cover, so the cover does not show as a darker box.
    wash = pgTint(m.pageHead, cover.translation[0], cover.translation[1], cover.width, cover.height, "panel")
    m.pageHead.RemoveChild(wash)
    m.pageHead.InsertChild(wash, 1)
    byDay = {}
    for each entry in entries
        if entry.date <> invalid
            if byDay[entry.date] = invalid then byDay[entry.date] = []
            byDay[entry.date].Push(entry)
        end if
    end for
    today = calendarTodayString()
    todayIdx = -1
    statusLabel = calendarRangeLabelLong(r)
    for c = 0 to 6
        day = calAddDays(r.start, c)
        x = 153.6 + c * 460
        dt = calDate(day)
        heading = dt.GetWeekday() + " " + Val(Mid(day, 9, 2)).ToStr() + " " + calendarMonthName(Val(Mid(day, 6, 2)), false)
        headRole = "ink"
        if day = today then headRole = "accent"
        headLabel = pgLabel(m.pageBody, x, 175, 0, 25, heading, 18.4, 640, headRole)
        if day = today
            ' Web's TODAY chip beside the day heading.
            hx = x + headLabel.textWidth + 18.5
            pgRound(m.pageBody, hx - 9, 175.5, PlayarrTextWidth("TODAY", 11.2, 640, 0.896) + 18, 22, 11, "lineStrong", -1, true)
            tl = pgLabel(m.pageBody, hx, 179.4, 0, 15, "TODAY", 11.2, 640, "accent", { tracking: 0.896 })
        end if
        list = byDay[day]
        y = 208.0
        if list <> invalid
            for each entry in calendarDayList(calendarGroupEntries(list))
                ch = calendarCard(m.pageBody, x, y, 440, entry, false)
                m.pageItems[m.pageItems.Count() - 1].sx = true
                y = y + ch + 13.1
            end for
        else
            pgLabel(m.pageBody, x, 209, 0, 26, "Nothing scheduled", 19.2, 400, "inkMuted")
        end if
    end for
    if m.pageItems.Count() > 0 then m.pageFocusIdx = 0
end sub

' Status chip (web .calendar-badge): tinted pill with the status text. Returns its width.
function calendarBadge(parent as Object, x as Float, y as Float, text as String, padX as Float) as Float
    ' Web .status-pill: the tone tints the fill and the border; the text is the theme ink. (x, y) is the text run's corner.
    tone = "inkSoft"
    fillRole = "badgeDefault"
    if text = "Available"
        tone = "success"
        fillRole = "badgeAvailable"
    end if
    if text = "Upcoming"
        tone = "brand"
        fillRole = "badgeUpcoming"
    end if
    if text = "Missing"
        tone = "danger"
        fillRole = "badgeMissing"
    end if
    w = PlayarrTextWidth(text, 13.44, 750, 0)
    pgTag(pgRound(parent, x - padX, y - 3.9, w + 2 * padX, 26.9, 13, fillRole), "fill", 13)
    pgRound(parent, x - padX, y - 3.9, w + 2 * padX, 26.9, 13, tone, 153, true)
    l = pgLabel(parent, x, y, w + 4, 19, text, 13.44, 750, "ink")
    return w + 2 * padX
end function

sub calendarAction(item as Object)
    a = item.action
    m.calendarFocusAction = a
    m.calendarPlaceFirst = false
    if a = "calPrev" or a = "calNext"
        calendarEnsureRange()
        dir = 1
        if a = "calPrev" then dir = -1
        if m.calendarView = "month"
            m.calendarAnchor = calAddMonths(m.calendarAnchor, dir)
        else if m.calendarView = "week"
            m.calendarAnchor = calAddDays(m.calendarAnchor, 7 * dir)
        else
            m.calendarAnchor = calAddDays(m.calendarAnchor, 30 * dir)
        end if
        loadCalendar()
        renderCalendar()
    else if a = "calToday"
        m.calendarAnchor = invalid
        calendarEnsureRange()
        loadCalendar()
        renderCalendar()
    else if a = "calView"
        dialog = CreateObject("roSGNode", "Dialog")
        dialog.title = "Calendar view"
        dialog.buttons = ["Month", "Week", "Agenda"]
        dialog.ObserveField("buttonSelected", "onCalendarViewButton")
        dialog.ObserveField("wasClosed", "onCalendarViewDialogClosed")
        m.calendarViewDialogPendingClose = false
        m.top.dialog = dialog
        if m.artTelemetryEnabled = true then parityEmit("calendarDialog", "open")
    else if a = "cell"
        m.calendarFocusAction = ""
        m.calendarPlaceFirst = true
        m.calendarAnchor = item.data
        m.calendarView = "agenda"
        parityEmit("calendarView", m.calendarView)
        loadCalendar()
        renderCalendar()
    else if a = "calPlay"
        requestPlayback(item.data)
    else if a = "calOpen"
        openWorkDetail({ id: item.data, title: "", kind: "" }, "home")
    else if a = "calWatch"
        entry = item.data
        if entry.snapshot <> invalid then sendApi("watchlistAdd", "POST", "/api/v1/watchlist", entry.snapshot, true)
    else if a = "calLink"
        sendApi("calendarFeed", "POST", "/api/v1/calendar/feed", {}, true)
    else if a = "calFilters"
        calFiltersOpen()
    end if
    if a = "calPrev" or a = "calNext" or a = "calToday" or a = "cell" then pageFocusRender()
end sub

sub onCalendarViewDialogClosed()
    if m.artTelemetryEnabled <> true then return
    if m.calendarViewDialogPendingClose <> true then return
    m.calendarViewDialogPendingClose = false
    parityEmit("calendarDialog", "closed")
end sub

sub onCalendarViewButton(event as Object)
    index = event.GetData()
    if m.top.dialog <> invalid
        m.calendarViewDialogPendingClose = true
        m.top.dialog.close = true
    end if
    views = ["month", "week", "agenda"]
    if index >= 0 and index < views.Count()
        m.calendarView = views[index]
        parityEmit("calendarView", m.calendarView)
        m.calendarFocusAction = "calView"
        loadCalendar()
        renderCalendar()
        pageFocusRender()
    end if
end sub



sub acceptCalendarFeed(data as Dynamic)
    dialog = CreateObject("roSGNode", "Dialog")
    dialog.title = "Calendar link"
    if data <> invalid and data.url <> invalid
        dialog.message = ["Add this address to a calendar app that can subscribe to a feed:", data.url]
    else
        dialog.message = ["The calendar link could not be created."]
    end if
    dialog.buttons = ["OK"]
    dialog.ObserveField("buttonSelected", "onSimpleDialogButton")
    m.top.dialog = dialog
end sub

sub onSimpleDialogButton(event as Object)
    if m.top.dialog <> invalid then m.top.dialog.close = true
end sub

' ---------------------------------------------------------------------------
' Customise Home: per-user rail visibility and order, saved on every change (GET/PUT/DELETE /api/v1/home/rails/preferences).

sub renderCustomise()
    pageBegin("Customise Home", 729.6)
    rails = []
    if m.pageData <> invalid and m.pageData.rails <> invalid then rails = m.pageData.rails
    if m.pageStatus = "loading" and rails.Count() = 0
        pgLabel(m.pageBody, 786, 120, 600, 30, "Loading your Home rails…", 14, 400, "inkMuted")
        return
    end if
    pgLabel(m.pageBody, 786, 110, 1000, 24, "Choose which rails appear on Home and in what order.", 14, 400, "inkMuted")
    for i = 0 to rails.Count() - 1
        y = 160 + i * 84.0
        hidden = rails[i].hidden = true
        pgRound(m.pageBody, 786, y, 1048, 68, 12, "surfaceStrong")
        titleRole = "ink"
        if hidden then titleRole = "inkMuted"
        pgLabel(m.pageBody, 810, y, 640, 68, rails[i].title, 18, 700, titleRole, { vertAlign: "center" })
        shown = "Hide"
        if hidden then shown = "Show"
        pgButton(m.pageBody, 1480, y + 9, 50, shown, "secondary", "railToggle", i, 22)
        pgRound(m.pageBody, 1630, y + 9, 50, 50, 25, "surface")
        pgRound(m.pageBody, 1630, y + 9, 50, 50, 25, "line", -1, true)
        pgIcon(m.pageBody, 1646, y + 25, 18, "arrow-up.png", "inkSoft")
        pgFocusable(1630, y + 9, 50, 50, 25, "railUp", i)
        pgRound(m.pageBody, 1700, y + 9, 50, 50, 25, "surface")
        pgRound(m.pageBody, 1700, y + 9, 50, 50, 25, "line", -1, true)
        pgIcon(m.pageBody, 1716, y + 25, 18, "arrow-down.png", "inkSoft")
        pgFocusable(1700, y + 9, 50, 50, 25, "railDown", i)
    end for
    pgButton(m.pageBody, 786, 160 + rails.Count() * 84.0 + 12, 58, "Reset to default", "secondary", "railReset", invalid, 24)
end sub

sub customiseAction(item as Object)
    a = item.action
    if m.pageData = invalid or m.pageData.rails = invalid then return
    rails = m.pageData.rails
    if a = "railReset"
        sendApi("railPrefsReset", "DELETE", "/api/v1/home/rails/preferences", invalid, true)
        m.homeRailsChanged = true
        return
    end if
    i = item.data
    if i = invalid or i < 0 or i >= rails.Count() then return
    if a = "railToggle"
        rails[i].hidden = not (rails[i].hidden = true)
    else if a = "railUp" and i > 0
        t = rails[i]
        rails[i] = rails[i - 1]
        rails[i - 1] = t
    else if a = "railDown" and i < rails.Count() - 1
        t = rails[i]
        rails[i] = rails[i + 1]
        rails[i + 1] = t
    else
        return
    end if
    order = []
    hiddenIds = []
    for each rail in rails
        order.Push(rail.id)
        if rail.hidden = true then hiddenIds.Push(rail.id)
    end for
    sendApi("railPrefsSave", "PUT", "/api/v1/home/rails/preferences", { order: order, hidden: hiddenIds }, true)
    m.homeRailsChanged = true
    keep = m.pageFocusIdx
    renderCustomise()
    m.pageFocusIdx = keep
    pageFocusRender()
end sub

sub pageLeaveToHome()
    if m.pageKind = "customise" and m.homeRailsChanged = true
        m.homeRailsChanged = false
        enterHome(m.currentProfileName)
        return
    end if
    showOnly("home")
    m.top.screenState = "home"
    focusCurrentHomeRail()
end sub

' ---------------------------------------------------------------------------
' Household gate (web HouseholdBlockedScreen): while the profile is outside its schedule or out of budget the app shows
' "Not available right now" with "Ask a guardian for more time" and "Switch profile". The server decides; this only
' polls GET /api/v1/household/status (every 30 s and on entering Home) so the screen appears before a request fails.

sub householdPoll()
    if m.refreshToken = invalid or m.refreshToken = "" then return
    sendApi("householdStatus", "GET", "/api/v1/household/status", invalid, true)
end sub

sub acceptHouseholdStatus(data as Dynamic)
    if m.designPinned = true and m.householdBlock <> invalid then return ' design route /household: keep the staged gate screen
    m.householdBlock = invalid
    m.householdRemainingMinutes = householdRemainingMinutes(data)
    if data <> invalid
        if data.state = "outside_schedule"
            m.householdBlock = { kind: "schedule", until: data.next_start_at }
        else if data.state = "budget_exhausted"
            m.householdBlock = { kind: "budget", until: data.resets_at }
        end if
    end if
    if m.householdBlock <> invalid
        if m.top.screenState <> "page" or m.pageKind <> "household"
            openPage("household")
        end if
    else
        m.householdNote = ""
        m.householdSending = false
        if m.top.screenState = "page" and m.pageKind = "household"
            enterHome(m.currentProfileName)
        end if
    end if
end sub

function householdRemainingMinutes(data as Dynamic) as Integer
    if data = invalid or data.state <> "allowed" then return -1
    best = -1.0
    if data.remaining_seconds <> invalid
        best = data.remaining_seconds / 60.0
    end if
    if data.window_ends_at <> invalid and data.window_ends_at <> ""
        endDt = CreateObject("roDateTime")
        endDt.FromISO8601String(data.window_ends_at)
        nowDt = CreateObject("roDateTime")
        diffMin = (endDt.AsSeconds() - nowDt.AsSeconds()) / 60.0
        if best < 0 or diffMin < best then best = diffMin
    end if
    if best < 0 then return -1
    rounded = Int(best)
    if best > rounded then rounded = rounded + 1
    if rounded < 0 then rounded = 0
    if rounded <= 60 then return rounded
    return -1
end function

sub acceptHouseholdAsk(ok as Boolean)
    m.householdSending = false
    if ok
        m.householdNote = "Request sent. A guardian can approve it on their profile."
    else
        m.householdNote = "Couldn't send the request. Try again."
    end if
    if m.top.screenState = "page" and m.pageKind = "household"
        renderHousehold()
        pageFocusRender()
    end if
end sub

function householdUntilText(iso as Dynamic) as String
    if iso = invalid or iso = "" then return ""
    dt = CreateObject("roDateTime")
    dt.FromISO8601String(iso)
    dt.ToLocalTime()
    return calendarDayHeading(dt, true) + ", " + calendarTime(dt)
end function

sub renderHousehold()
    pageBegin("", 0)
    m.pageHead.removeChildrenIndex(m.pageHead.getChildCount(), 0)
    m.pageItems = []
    block = m.householdBlock
    title = "Not available right now"
    description = "This profile can’t watch at this time."
    if block <> invalid
        until = householdUntilText(block.until)
        if block.kind = "schedule"
            if until <> "" then description = "This profile can watch again at " + until + "."
        else
            title = "That’s all for today"
            description = "Today’s watch time is used up."
            if until <> "" then description = "Today’s watch time is used up. It resets at " + until + "."
        end if
    end if
    pgRound(m.pageBody, 742.8, 129.6, 164, 164, 82, "surface", 138)
    pgRound(m.pageBody, 742.8, 129.6, 164, 164, 82, "line", -1, true)
    pgIcon(m.pageBody, 804, 191, 40, "icon-empty.png", "brand")
    pgLabel(m.pageBody, 948.8, 181, 460, 36, title, 22, 700, "ink")
    pgLabel(m.pageBody, 948.8, 223.7, 240, 34, description, 11, 400, "inkMuted", { wrap: true, maxLines: 2 })
    askW = pgButton(m.pageBody, 723.6, 313.6, 50, "Ask a guardian for more time", "secondary", "hhAsk", invalid, 26)
    pgButton(m.pageBody, 723.6 + askW + 12, 313.6, 50, "Switch profile", "secondary", "hhSwitch", invalid, 26)
    if m.householdNote <> invalid and m.householdNote <> "" then pgLabel(m.pageBody, 723.6, 384, 900, 24, m.householdNote, 13, 400, "inkMuted")
end sub

sub householdAction(item as Object)
    if item.action = "hhSwitch"
        loadProfiles()
    else if item.action = "hhAsk"
        if m.householdSending = true then return
        m.householdSending = true
        subject = "schedule"
        if m.householdBlock <> invalid and m.householdBlock.kind = "budget" then subject = "budget"
        sendApi("householdAsk", "POST", "/api/v1/household/approvals", { kind: "time", subject: subject }, true)
        m.householdNote = "Sending request..."
        renderHousehold()
        pageFocusRender()
    end if
end sub

' Library header chrome (web .tv-library-heading): round back button, a divider before the title count, and the Filters pill.
sub browseChromeInit()
    holder = m.top.findNode("browseGroup")
    pgBackButton(holder, 153.6)
    m.browseDivider = pgRect(holder, 348, 73, 1, 16, "line")
    m.browseRule = pgRect(holder, 226.6, 112, 1, 1, "line")
    tx = shellActionX()
    ty = shellActionY(0)
    pgShellTile(holder, tx, ty, "Filters", "tile-filters.png")
    m.browseFiltersRing = CreateObject("roSGNode", "Poster")
    m.browseFiltersRing.uri = "pkg:/images/round-ring-r12.9.png"
    m.browseFiltersRing.translation = [tx - 3, ty - 3]
    m.browseFiltersRing.width = 68
    m.browseFiltersRing.height = 78
    ThemeSetRole(m.browseFiltersRing, "focusRing")
    m.browseFiltersRing.blendColor = ThemeColor("focusRing")
    m.browseFiltersRing.visible = false
    holder.AppendChild(m.browseFiltersRing)
end sub

' ---------------------------------------------------------------------------
' Scroll edge fades (one component for every scrollable area): a page-background ramp where content continues off-screen.
' Rails: the left fade sits in the gutter left of the track start (cards scrolled past the start line vanish under it);
' grids and panels fade at the top and bottom.

function pgFade(parent as Object, side as String, x as Float, y as Float, w as Float, h as Float) as Object
    fade = CreateObject("roSGNode", "Poster")
    fade.uri = "pkg:/images/edge-fade-" + side + ".png"
    fade.translation = [x, y]
    fade.width = w
    fade.height = h
    fade.blendColor = ThemeColor("bg")
    ThemeSetRole(fade, "bg")
    fade.visible = false
    parent.AppendChild(fade)
    return fade
end function

sub edgeFadesInit()
    home = m.top.findNode("homeGroup")
    m.homeFadeLeft = pgFade(home, "l", 729.6, 170, 53.76, 670)
    m.homeFadeRight = pgFade(home, "r", 1824, 170, 96, 670)
    ' Web Home and title pages fade out at the bottom edge where the rails continue; the Roku draws it while a rail shows there.
    m.homeFadeBottom = pgFade(home, "b", 740, 1020.6, 1110, 59.4)
    m.homeFadeBottom.visible = true
    m.detailFadeBottom = pgFade(m.top.findNode("detailGroup"), "b", 740, 1020.6, 1110, 59.4)
    browse = m.top.findNode("browseGroup")
    m.browseFadeTop = pgFade(browse, "t", 740, 128, 1110, 40)
    m.browseFadeBottom = pgFade(browse, "b", 740, 1020.6, 1110, 59.4)
    m.pageFadeTop = pgFade(m.top.findNode("pageGroup"), "t", 0, 128, 1920, 56)
    m.pageFadeBottom = pgFade(m.top.findNode("pageGroup"), "b", 0, 1020.6, 1920, 59.4)
end sub

' Home rails: the left fade once the rail is scrolled, the right fade while more cards continue past the edge.
sub homeFadesUpdate(itemIndex as Integer, total as Integer)
    m.homeFadeLeft.visible = itemIndex > 0
    m.homeFadeRight.visible = total - itemIndex > 5
end sub

sub browseFadesUpdate(itemIndex as Integer)
    row = Int(itemIndex / 3)
    totalRows = Int((m.browseItems.Count() + 2) / 3)
    m.browseFadeTop.visible = row > 0
    m.browseFadeBottom.visible = (row + 3 < totalRows) or (m.browseTotal <> invalid and m.browseItems.Count() < m.browseTotal)
end sub

sub pageFadesUpdate(contentBottom as Float)
    m.pageFadeTop.visible = m.pageScrollY < 0
    m.pageFadeBottom.visible = contentBottom + m.pageScrollY > 1040
end sub

' Web page header: the subtitle sits beside the title after a thin vertical divider (not pink); it wraps under the title,
' above a hairline as wide as the title, only when it does not fit before the clock.
sub layoutHeaderSub(titleW as Float, label as Object, divider as Object, rule as Object, text as String)
    label.spec = { text: text, size: 11.14, weight: 680, tracking: 0.045 * 11.14, role: "ink", upper: true, width: 520, lineHeight: 16.7, maxLines: 1 }
    x = 226.6 + titleW + 24
    if x + 1 + 24 + label.textWidth <= 462
        divider.translation = [x, 73]
        divider.width = 1
        divider.height = 16
        divider.visible = true
        rule.visible = false
        label.translation = [x + 23, 72.8]
    else
        divider.visible = false
        rule.translation = [226.6, 112]
        rule.width = titleW
        rule.height = 1
        rule.visible = true
        label.translation = [226.6, 119.1]
    end if
end sub
