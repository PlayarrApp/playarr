import PlayarrKit
import SwiftUI

/// Release Calendar on the web TV grid: header with period controls, the month button and the
/// agenda for the window. All filtering and grouping comes from `CalendarViewModel` (shared with iOS).
struct TVCalendarView: View {
    @Environment(TVAppEnvironment.self) private var environment
    @Environment(TVDisplayPreferences.self) private var displayPreferences
    @State private var viewModel: CalendarViewModel?
    /// The open side panel (web: the action column's Calendar link and Filters drawers).
    @State private var panel: Panel?
    @FocusState private var focusedEntry: String?

    private enum Panel { case link, filters }
    private static let todayFocus = "calendar-today"
    private static let filtersFocus = "calendar-filters"

    var body: some View {
        ZStack(alignment: .topLeading) {
            TVWebPageBase()
            if let viewModel {
                content(viewModel)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .ignoresSafeArea()
        #if !os(macOS)
        // Web `data-tv-focus-default`: RIGHT from the nav rail lands on Today (row 28.961).
        .defaultFocus($focusedEntry, Self.todayFocus)
        #endif
        #if DEBUG && (os(tvOS) || os(macOS))
        .onChange(of: viewModel?.mode) { _, mode in TVParityState.setCalendarView(mode?.rawValue) }
        .onChange(of: panel) { _, p in TVParityState.setPanel(p == .filters ? "filters" : nil) }
        #endif
        .task(id: "\(environment.serverURL?.absoluteString ?? "")-\(displayPreferences.resolvedLanguage.rawValue)") {
            // Parity captures freeze the clock and the zone (the web reference does the same); users get their own.
            var calendar = Calendar(identifier: .gregorian)
            calendar.locale = displayPreferences.locale
            let firstWeekday = TVParityLaunch.pinnedClock ? 2 : calendar.firstWeekday
            let model = CalendarViewModel(
                transport: environment.apiClient,
                zone: TVParityLaunch.pinnedClock ? (TimeZone(identifier: "UTC") ?? .current) : .current,
                firstWeekday: firstWeekday,
                now: { TVParityLaunch.pinnedClock ? TVParityLaunch.frozenNow : Date() }
            )
            viewModel = model
            await model.setMode(.agenda)
            await model.load()
        }
    }

    @ViewBuilder
    private func content(_ model: CalendarViewModel) -> some View {
        if model.mode == .agenda, let item = selectedAgendaItem(model), let entry = item.entries.first {
            TVKeyArt(url: entry.posterURL.flatMap { environment.apiClient.artworkURL(forPath: $0) })
            TVStageWash()
            // Web `ListPanel`: the frosted right-hand surface the agenda list sits on (x 729.6, 1190.4 wide, full height).
            TVRailPanelGradient(width: TVWeb.railWidth, bleed: false)
            agendaDetail(entry, item: item, today: model.today, model: model)
        }

        TVPageHeader(title: displayPreferences.t("pages.calendar.title", fallback: "Calendar"), backName: displayPreferences.t("pages.calendar.backToHome", fallback: "Back to home"))

        // Web header controls, top right: the date range button, previous, Today, next (one group).
        rangeButton(model)
        roundControl("\u{2190}", name: displayPreferences.t("pages.calendar.previous", fallback: "Previous"), x: 1628.5) { Task { await model.step(-1) } }
        pillControl(displayPreferences.t("pages.calendar.today", fallback: "Today"), x: 1693.8, width: displayPreferences.isThai ? 104 : 84, focusId: Self.todayFocus, isToday: true) { Task { await model.goToToday() } }
        roundControl("\u{2192}", name: displayPreferences.t("pages.calendar.next", fallback: "Next"), x: 1793.2) { Task { await model.step(1) } }

        // Side-panel buttons stack in the shell action column, in registration order.
        pill(displayPreferences.t("pages.calendar.subscription.title", fallback: "Calendar link"), symbol: "bell", slot: 0, focusId: "calendar-pill-link") {
            panel = .link
            Task { await model.loadFeedStatus() }
        }
        pill(displayPreferences.t("pages.library.filters", fallback: "Filters"), symbol: "slider.horizontal.3", slot: 1, focusId: Self.filtersFocus, isFilters: true) { panel = .filters }

        switch model.loadState {
        case .loading:
            skeleton(model.mode)
        case .failed(let message):
            Text(message)
                .font(TVTheme.font(size: 19.2, weight: .regular))
                .foregroundStyle(DesignTokens.Color.stateError)
                .parityLayout(text: message, size: 19.2, weight: Int(TVTheme.cssWeight(.regular)), color: DesignTokens.Color.stateError)
                .placed(x: 153.6, y: 260, w: 900)
        case .loaded:
            switch model.mode {
            case .agenda:
                if model.filteredEntries.isEmpty {
                    let emptyText = displayPreferences.t("pages.calendar.emptyTitle", fallback: "Nothing scheduled")
                    Text(emptyText)
                        .font(TVTheme.font(size: 22.4, weight: .bold))
                        .foregroundStyle(DesignTokens.Color.textPrimary)
                        .parityLayout(text: emptyText, size: 22.4, weight: Int(TVTheme.cssWeight(.bold)), color: DesignTokens.Color.textPrimary)
                        .placed(x: TVWeb.gridLeft, y: 170, w: 600, h: displayPreferences.isThai ? 42 : 33.6)
                } else {
                    agendaList(model)
                }
            case .week:
                weekView(model)
            case .month:
                monthView(model)
            }
        }

        if panel != nil {
            // The open drawer is modal (web): a transparent shield keeps focus out of the page behind it.
            Color.clear.contentShape(Rectangle()).frame(width: 1920, height: 1080).focusable(false)
        }
        switch panel {
        case .filters:
            TVDrawer(kicker: displayPreferences.t("pages.calendar.title", fallback: "Calendar"), title: displayPreferences.t("pages.library.filters", fallback: "Filters"), onClose: { panel = nil }) {
                TVChoiceSection(
                    title: displayPreferences.t("pages.calendar.viewsLabel", fallback: "View"),
                    options: [
                        (CalendarViewMode.agenda, displayPreferences.t("pages.calendar.viewAgenda", fallback: "Agenda")),
                        (.week, displayPreferences.t("pages.calendar.viewWeek", fallback: "Week")),
                        (.month, displayPreferences.t("pages.calendar.viewMonth", fallback: "Month")),
                    ],
                    selection: Binding(get: { model.mode }, set: { mode in Task { await model.setMode(mode) } })
                )
            }
            .zIndex(30)
        case .link:
            TVDrawer(kicker: displayPreferences.t("pages.calendar.title", fallback: "Calendar"), title: displayPreferences.t("pages.calendar.subscription.title", fallback: "Calendar link"), onClose: { panel = nil }) {
                calendarLink(model)
            }
            .zIndex(30)
        case nil:
            EmptyView()
        }
    }

    // MARK: Header

    /// Web `formatRangeButtonLabel`: "11 Oct \u{2013} 9 Nov" (agenda), "5 \u{2013} 11 Oct" (week), "Oct 2026" (month).
    private static func rangeLabel(_ model: CalendarViewModel, locale: Locale = Locale(identifier: "en_GB")) -> String {
        guard let start = CalendarDays.displayDate(model.window.start),
              let end = CalendarDays.displayDate(model.window.end) else { return model.windowTitle }
        switch model.mode {
        case .month:
            return CalendarDays.displayDate(model.anchor).map { format($0, "MMM yyyy", locale: locale) } ?? model.windowTitle
        case .week:
            let sameMonth = format(start, "MMM", locale: locale) == format(end, "MMM", locale: locale)
            return sameMonth ? "\(format(start, "d", locale: locale)) \u{2013} \(format(end, "d MMM", locale: locale))"
                : "\(format(start, "d MMM", locale: locale)) \u{2013} \(format(end, "d MMM", locale: locale))"
        case .agenda:
            return "\(format(start, "d MMM", locale: locale)) \u{2013} \(format(end, "d MMM", locale: locale))"
        }
    }

    /// The range button cycles the view (Agenda, Week, Month); the Filters drawer sets it directly.
    private func rangeButton(_ model: CalendarViewModel) -> some View {
        let label = Self.rangeLabel(model, locale: displayPreferences.locale)
        let font = TVFontLoader.uiFont(mono: false, size: 14.72, weight: 720)
        let width = ceil((label as NSString).size(withAttributes: [.font: font]).width) + 40
        return pillControl(label, x: 1628.5 - 15.4 - width, width: width, focusId: "calendar-range") {
            let next: CalendarViewMode = model.mode == .agenda ? .week : model.mode == .week ? .month : .agenda
            Task { await model.setMode(next) }
        }
    }

    private func roundControl(_ glyph: String, name: String, x: CGFloat, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Text(glyph)
                .font(TVTheme.font(size: 14.72, css: 720))
                .foregroundStyle(DesignTokens.Color.textSecondary)
                .parityLayout(text: glyph, size: 14.72, weight: Int(720), color: DesignTokens.Color.textSecondary)
                .frame(width: 50, height: 50)
                .parityBox("button", text: name, radius: 25, fill: DesignTokens.Color.backgroundElevated)
                .accessibilityLabel(name)
                .background(Circle().fill(DesignTokens.Color.backgroundElevated))
                .overlay(Circle().stroke(DesignTokens.Stage.line.opacity(0.35), lineWidth: 1))
        }
        .buttonStyle(TVRingButtonStyle(cornerRadius: 25))
        .focusEffectDisabled()
        .disabled(TVParityLaunch.frozen)
        .placed(x: x, y: 56.2, w: 50, h: 50)
    }

    private func pillControl(_ label: String, x: CGFloat, width: CGFloat, focusId: String? = nil, isToday: Bool = false, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            TVHeaderPill(label: label, symbol: "", width: width, control: true)
        }
        .buttonStyle(TVRingButtonStyle(cornerRadius: 25))
        .focusEffectDisabled()
        .disabled(TVParityLaunch.frozen)
        #if os(macOS)
        // Web `data-tv-focus-default`: the Today button takes the page's first focus.
        .macPreferredFocus(isToday)
        .environment(\.macDownTo, isToday ? "calendar-filters" : nil)
        #else
        .focused($focusedEntry, equals: focusId ?? "calendar-control-\(label)")
        // Web: Down from Today goes to Filters.
        #if os(tvOS)
        .onMoveCommand { if isToday, $0 == .down { focusedEntry = Self.filtersFocus } }
        #endif
        #endif
        .placed(x: x, y: 56.2, w: width, h: 50)
    }

    // MARK: Agenda

    private func selectedAgendaItem(_ model: CalendarViewModel) -> CalendarItem? {
        let groups = model.dayGroups.filter { !$0.items.isEmpty }
        if let focusedEntry, let match = groups.lazy.flatMap(\.items).first(where: { $0.id == focusedEntry }) { return match }
        return model.selectedItem ?? groups.first?.items.first
    }

    /// Web agenda list (`ListPanel`): day headings and entry cards from x 783.4, 1033.4 wide; the details panel on the
    /// left follows focus as UP/DOWN moves (owner rule), Select opens the title.
    private func agendaList(_ model: CalendarViewModel) -> some View {
        let groups = model.dayGroups.filter { !$0.items.isEmpty }
        return ScrollView(.vertical, showsIndicators: false) {
            LazyVStack(alignment: .leading, spacing: 0) {
                ForEach(groups, id: \.day) { group in
                    dayHeading(group.day, today: model.today)
                        .frame(width: 1033.4, height: 44, alignment: .leading)
                        .parityBox("heading")
                        .padding(.bottom, 32)
                    ForEach(group.items, id: \.id) { item in
                        entryButton(item, width: 1033.4, today: model.today)
                            .padding(.bottom, 13.7)
                    }
                    Spacer().frame(height: 18.3)
                }
            }
            .padding(.top, 162 - 130)
            .padding(.bottom, 200)
        }
        // The list starts under the header row so the header controls stay reachable with UP (focus search).
        .parityBackdrop(DesignTokens.Stage.bg) // web: the list's text sits on the page background colour
        .mask(Self.topFade)
        .placed(x: TVWeb.gridLeft, y: 130, w: TVWeb.cardContentWidth + 30, h: 950, alignment: .topLeading)
    }

    private func dayHeading(_ day: String, today: String) -> some View {
        let headingText = Self.dayHeading(day, locale: displayPreferences.locale)
        let todayBadge = displayPreferences.t("pages.calendar.today", fallback: "TODAY").uppercased()
        return HStack(spacing: 10) {
            Text(headingText)
                .font(TVTheme.font(size: 18.4, css: 640))
                .foregroundStyle(DesignTokens.Stage.accent)
                .parityLayout(text: headingText, size: 18.4, weight: Int(640), color: DesignTokens.Stage.accent)
            if day == today {
                Text(todayBadge)
                    .font(TVTheme.font(size: 11.2, css: 640))
                    .tracking(0.896)
                    .foregroundStyle(DesignTokens.Stage.accent)
                    .parityLayout(text: todayBadge, size: 11.2, weight: Int(640), color: DesignTokens.Stage.accent, tracking: 0.896, radius: 11)
                    .padding(.horizontal, 9)
                    .frame(height: displayPreferences.isThai ? 26 : 22)
                    .overlay(Capsule().stroke(DesignTokens.Stage.accent.opacity(0.6), lineWidth: 1))
            }
        }
    }

    /// Web scroll edge fade at the top: content fades out before the header line.
    static let topFade = LinearGradient(
        stops: [.init(color: .clear, location: 0), .init(color: .black, location: 30 / 950), .init(color: .black, location: 1)],
        startPoint: .top, endPoint: .bottom
    )

    static func dayHeading(_ day: String, locale: Locale = Locale(identifier: "en_GB")) -> String {
        guard let date = CalendarDays.displayDate(day) else { return day }
        return format(date, "EEEE d MMMM", locale: locale)
    }

    /// A focusable entry card (web `.calendar-entry`, a solid media card): the card focus (lift, shadow, glow).
    private func entryButton(_ item: CalendarItem, width: CGFloat, today: String) -> some View {
        let focused = focusedEntry == item.id
        return NavigationLink {
            if let workID = item.entries.first?.workID {
                TVWorkDetailLoader(workID: workID)
            } else {
                Text("This title is not in your catalogue yet.")
                    .font(TVTheme.font(size: 19.2, css: 400))
                    .foregroundStyle(DesignTokens.Color.textSecondary)
                    .parityLayout(text: "This title is not in your catalogue yet.", size: 19.2, weight: Int(400), color: DesignTokens.Color.textSecondary)
            }
        } label: {
            entryCard(item, width: width, today: today)
                .modifier(TVCardFocusGlow(focused: focused, cornerRadius: 12))
                .shadow(color: Color(red: 56 / 255, green: 38 / 255, blue: 33 / 255).opacity(focused ? 0.3 : 0), radius: 24, y: 24)
                .offset(y: focused ? -7 : 0)
                .parityAnimation(.timingCurve(0.2, 0.8, 0.2, 1, duration: 0.26), value: focused)
        }
        .buttonStyle(TVFocusableCardButtonStyle())
        .focusEffectDisabled()
        .focused($focusedEntry, equals: item.id)
        .disabled(TVParityLaunch.frozen)
    }

    private func entryCard(_ item: CalendarItem, width: CGFloat, today: String) -> some View {
        let entry = item.entries.first
        let code = item.entries.count > 1
            ? (item.entries.count == 1 ? nil : "\(item.entries.count) episodes")
            : entry.flatMap { Self.episodeCode($0) }
        let subtitle = [code, item.entries.count > 1 ? nil : entry?.subtitle].compactMap { $0 }.joined(separator: " \u{00B7} ")
        let cardName = [Self.title(of: item), subtitle, entry?.releaseAt.map { Self.format($0, "HH:mm", locale: displayPreferences.locale) } ?? displayPreferences.t("pages.calendar.allDay", fallback: "All day"), entry.map { releaseLabel($0) } ?? "", entry.map { kindLabel($0) } ?? "", TVStatusPill.label(Self.tone(of: item, today: today), language: displayPreferences.resolvedLanguage)].filter { !$0.isEmpty }.joined(separator: " ")
        let available = item.entries.allSatisfy(\.hasFile)
        return HStack(alignment: .center, spacing: 14.4) {
            posterView(entry)
                .frame(width: 40, height: 60)
                .clipShape(RoundedRectangle(cornerRadius: 6, style: .continuous))
                .parityBox("image", radius: 6, fill: DesignTokens.Stage.surfaceSoft)
            VStack(alignment: .leading, spacing: 2.4) {
                Text(Self.title(of: item))
                    .font(TVTheme.font(size: 19.2, css: 640))
                    .foregroundStyle(DesignTokens.Color.textPrimary)
                    .lineLimit(1)
                    .parityLayout(text: Self.title(of: item), size: 19.2, weight: Int(640), color: DesignTokens.Color.textPrimary)
                    .frame(height: 28.8)
                if !subtitle.isEmpty {
                    Text(subtitle)
                        .font(TVTheme.font(size: 19.2, css: 400))
                        .foregroundStyle(DesignTokens.Color.textSecondary)
                        .lineLimit(1)
                        .parityLayout(text: subtitle, size: 19.2, weight: Int(400), color: DesignTokens.Color.textSecondary)
                        .frame(height: 28.8)
                }
                HStack(alignment: .top, spacing: 12) {
                    let timeText = entry?.releaseAt.map { Self.format($0, "HH:mm", locale: displayPreferences.locale) } ?? displayPreferences.t("pages.calendar.allDay", fallback: "All day")
                    Text(timeText)
                        .parityLayout(text: timeText, size: 12.8, weight: 400, color: DesignTokens.Color.textDisabled)
                    Text(entry.map { releaseLabel($0) } ?? "")
                        .parityLayout(text: entry.map { releaseLabel($0) } ?? "", size: 12.8, weight: 400, color: DesignTokens.Color.textDisabled)
                    Text(entry.map { kindLabel($0) } ?? "")
                        .parityLayout(text: entry.map { kindLabel($0) } ?? "", size: 12.8, weight: 400, color: DesignTokens.Color.textDisabled)
                    // Web: the pill sits 2.8 below the text line it shares (baseline alignment with the larger pill type)
                    TVStatusPill(tone: Self.tone(of: item, today: today))
                        .padding(.top, 2.8)
                }
                .font(TVTheme.font(size: 12.8, css: 400))
                .foregroundStyle(DesignTokens.Color.textDisabled)
                .frame(height: 26.6, alignment: .top)
            }
            Spacer(minLength: 0)
        }
        .padding(.leading, 16)
        .padding(.trailing, 12)
        // Web: the card is the poster (60) plus 9 pt above and below, or its three text lines plus the same padding when taller.
        .frame(width: width, height: subtitle.isEmpty ? 78 : 106.9)
        .accessibilityLabel(cardName)
        .parityBox("button", text: cardName, radius: 12, fill: DesignTokens.Stage.surfaceStrong)
        .background(RoundedRectangle(cornerRadius: 12, style: .continuous).fill(DesignTokens.Stage.surfaceStrong))
        .overlay(RoundedRectangle(cornerRadius: 12, style: .continuous).stroke(DesignTokens.Stage.line.opacity(0.3), lineWidth: 1))
        // The left border shows availability: we have it (playable) or not (owner rule).
        .overlay(alignment: .leading) {
            UnevenRoundedRectangle(topLeadingRadius: 12, bottomLeadingRadius: 12, style: .continuous)
                .fill(available ? DesignTokens.Stage.success : DesignTokens.Stage.inkMuted)
                .frame(width: 4)
        }
    }

    /// Web `entryPillTone` / `itemPillTone`: have it, not out yet, out but absent, or nothing to report.
    static func tone(of item: CalendarItem, today: String) -> TVStatusPill.Tone {
        let tones = item.entries.map { entry -> TVStatusPill.Tone in
            if entry.hasFile { return .available }
            if entry.date > today { return .upcoming }
            return entry.monitored ? .missing : .neutral
        }
        for tone in [TVStatusPill.Tone.missing, .upcoming, .neutral] where tones.contains(tone) { return tone }
        return .available
    }

    // MARK: Week

    /// Web week view: one 440-wide column per day (pitch 460) on a horizontal track; LEFT/RIGHT between days, UP/DOWN
    /// between entries (owner rule).
    private func weekView(_ model: CalendarViewModel) -> some View {
        let byDay = Dictionary(uniqueKeysWithValues: model.dayGroups.map { ($0.day, $0.items) })
        return ScrollView(.horizontal, showsIndicators: false) {
            HStack(alignment: .top, spacing: 20) {
                ForEach(model.window.days, id: \.self) { day in
                    VStack(alignment: .leading, spacing: 13.6) {
                        dayHeading(day, today: model.today)
                            .frame(height: 27.6, alignment: .leading)
                            .padding(.bottom, -15.2) // 6.4 to the first card (spacing 13.6, list inset 8)
                        let items = byDay[day] ?? []
                        if items.isEmpty {
                            let emptyText = displayPreferences.t("pages.calendar.emptyTitle", fallback: "Nothing scheduled")
                            Text(emptyText)
                                .font(TVTheme.font(size: 19.2, css: 400))
                                .foregroundStyle(DesignTokens.Color.textDisabled)
                                .parityLayout(text: emptyText, size: 19.2, weight: Int(400), color: DesignTokens.Color.textDisabled)
                                .padding(.top, 9)
                        }
                        ScrollView(.vertical, showsIndicators: false) {
                            VStack(alignment: .leading, spacing: 13.6) {
                                ForEach(items, id: \.id) { item in
                                    entryButton(item, width: 440, today: model.today)
                                }
                            }
                            .padding(.vertical, 8)
                        }
                        .scrollClipDisabled()
                        .frame(width: 440, height: 1080 - 208 - 40, alignment: .topLeading)
                        .mask(Self.topFade)
                    }
                    .frame(width: 440, alignment: .topLeading)
                    .focusSection()
                }
            }
            .padding(.leading, 153.6)
            .padding(.trailing, 120)
            .padding(.top, 174 - 140)
        }
        .scrollClipDisabled()
        .placed(x: 0, y: 140, w: 1920, h: 940, alignment: .topLeading)
    }

    // MARK: Month

    /// Web month grid: weekday row at y 174, then 7 columns of 237.6 wide cells from (153.6, 204.8) filling the space to
    /// y 961.3; up to four text lines with an availability dot, the day number and "+N more" at the foot. Select opens
    /// the agenda at that day (web).
    private func monthView(_ model: CalendarViewModel) -> some View {
        let days = model.window.days
        let rows = max(1, days.count / 7)
        let cellH = (961.3 - 204.8) / CGFloat(rows)
        let byDay = Dictionary(uniqueKeysWithValues: model.dayGroups.map { ($0.day, $0.items) })
        let month = String(model.anchor.prefix(7))
        let weekdays = Self.weekdayHeaders(locale: displayPreferences.locale, pinnedMonday: TVParityLaunch.pinnedClock)
        return ZStack(alignment: .topLeading) {
            ForEach(Array(weekdays.enumerated()), id: \.offset) { index, name in
                Text(name.uppercased())
                    .font(TVTheme.font(size: 12, css: 400))
                    .tracking(0.96)
                    .foregroundStyle(DesignTokens.Color.textDisabled)
                    .parityLayout(text: name.uppercased(), size: 12, weight: Int(400), color: DesignTokens.Color.textDisabled, tracking: 0.96)
                    .frame(width: 237.6, height: displayPreferences.isThai ? 34 : 30.8)
                    .placed(x: 153.6 + 237.6 * CGFloat(index), y: 174, w: 237.6, h: displayPreferences.isThai ? 34 : 30.8)
            }
            ForEach(Array(days.enumerated()), id: \.element) { index, day in
                monthCell(day: day, items: byDay[day] ?? [], outside: !day.hasPrefix(month), height: cellH, model: model)
                    .placed(x: 153.6 + 237.6 * CGFloat(index % 7), y: 204.8 + cellH * CGFloat(index / 7), w: 237.6, h: cellH)
            }
        }
    }

    private func monthCell(day: String, items: [CalendarItem], outside: Bool, height: CGFloat, model: CalendarViewModel) -> some View {
        let shown = Array(items.prefix(4))
        return Button {
            Task {
                await model.setMode(.agenda)
                await model.goTo(day)
            }
        } label: {
            ZStack(alignment: .topLeading) {
                Rectangle()
                    .fill(outside ? DesignTokens.Stage.surfaceSoft.opacity(0.4) : Color.clear)
                    .overlay(Rectangle().stroke(DesignTokens.Stage.line.opacity(0.25), lineWidth: 0.5))
                VStack(alignment: .leading, spacing: 10.4) {
                    ForEach(shown, id: \.id) { item in
                        HStack(spacing: 7.2) {
                            Circle().fill(Self.toneColour(Self.tone(of: item, today: model.today))).frame(width: 8.8, height: 8.8)
                                .parityBox("container", radius: 50, fill: Self.toneColour(Self.tone(of: item, today: model.today)))
                                .padding(.leading, 5.6)
                            Text(item.entries.count > 1 ? "\(Self.title(of: item)) \u{00B7} \(item.entries.count)\u{00D7}" : Self.title(of: item))
                                .font(TVTheme.font(size: 12.48, css: item.entries.count > 1 ? 680 : 400))
                                .foregroundStyle(DesignTokens.Color.textPrimary)
                                .lineLimit(1)
                                .parityLayout(text: item.entries.count > 1 ? "\(Self.title(of: item)) \u{00B7} \(item.entries.count)\u{00D7}" : Self.title(of: item), size: 12.48, weight: Int(item.entries.count > 1 ? 680 : 400), color: DesignTokens.Color.textPrimary)
                        }
                        .frame(width: 226, height: 44, alignment: .leading)
                        .padding(.leading, -5.6)
                    }
                }
                .padding(.leading, 11.4)
                .padding(.top, 1.8)
                .padding(.trailing, 8)
                HStack(spacing: 6) {
                    Text(String(Int(day.suffix(2)) ?? 0))
                        .font(TVTheme.font(size: 12.8, css: 640))
                        .foregroundStyle(outside ? DesignTokens.Stage.inkMuted : DesignTokens.Stage.ink)
                        .parityLayout(text: String(Int(day.suffix(2)) ?? 0), size: 12.8, weight: 640, color: outside ? DesignTokens.Stage.inkMuted : DesignTokens.Stage.ink)
                    if items.count > shown.count {
                        let moreText = displayPreferences.tf("pages.calendar.more", ["count": String(items.count - shown.count)], fallback: "+\(items.count - shown.count) more")
                        Text(moreText)
                            .font(TVTheme.font(size: 12.48, css: 400))
                            .foregroundStyle(DesignTokens.Color.textSecondary)
                            .parityLayout(text: moreText, size: 12.48, weight: Int(400), color: DesignTokens.Color.textSecondary)
                    }
                }
                .padding(.leading, 8.8)
                .frame(maxHeight: .infinity, alignment: .bottomLeading)
                .padding(.bottom, 15.4)
            }
            .frame(width: 237.6, height: height, alignment: .topLeading) // the negative-padded entries must not re-centre the cell
            .parityBox("container", fill: outside ? DesignTokens.Stage.surfaceSoft : DesignTokens.Stage.surface, alpha: outside ? 0.4 : 1)
            .parityBackdrop(DesignTokens.Stage.surface)
        }
        .buttonStyle(TVRingButtonStyle(cornerRadius: 0))
        .focusEffectDisabled()
        .disabled(TVParityLaunch.frozen)
    }

    static func toneName(_ tone: TVStatusPill.Tone) -> String {
        switch tone {
        case .available: return "Available"
        case .upcoming: return "Upcoming"
        case .missing: return "Missing"
        case .neutral: return ""
        }
    }

    static func toneColour(_ tone: TVStatusPill.Tone) -> Color {
        switch tone {
        case .available: return DesignTokens.Stage.success
        case .upcoming: return DesignTokens.Stage.brandPink
        case .missing: return DesignTokens.Stage.danger
        case .neutral: return DesignTokens.Stage.inkSoft
        }
    }

    // MARK: Loading and the calendar link

    /// Skeletons keep the final geometry (owner rule): grey day headings and cards for the list views, cells for the month.
    @ViewBuilder
    private func skeleton(_ mode: CalendarViewMode) -> some View {
        let block = DesignTokens.Stage.surfaceSoft
        if mode == .month {
            ForEach(0..<35, id: \.self) { index in
                Rectangle().fill(block.opacity(0.35))
                    .padding(1)
                    .placed(x: 153.6 + 237.6 * CGFloat(index % 7), y: 204.8 + 151.3 * CGFloat(index / 7), w: 237.6, h: 151.3)
            }
        } else {
            ForEach(0..<5, id: \.self) { index in
                RoundedRectangle(cornerRadius: 12).fill(block.opacity(0.5))
                    .placed(x: TVWeb.gridLeft, y: 238 + 120.6 * CGFloat(index), w: TVWeb.cardContentWidth, h: 106.9)
            }
        }
    }

    @ViewBuilder
    private func calendarLink(_ model: CalendarViewModel) -> some View {
        VStack(alignment: .leading, spacing: 18) {
            Text.parityWrapped(displayPreferences.t("pages.calendar.subscription.description", fallback: "Add your releases to Google, Apple or Outlook Calendar with this private link. Anyone with the link can see your releases, so keep it secret."))
                .font(TVTheme.font(size: 12.48, css: 400))
                .foregroundStyle(DesignTokens.Color.textSecondary)
                .parityLayout(text: displayPreferences.t("pages.calendar.subscription.description", fallback: "Add your releases to Google, Apple or Outlook Calendar with this private link. Anyone with the link can see your releases, so keep it secret."), size: 12.48, weight: Int(400), color: DesignTokens.Color.textSecondary)
                .fixedSize(horizontal: false, vertical: true)
            switch model.feedState {
            case .unknown, .loading:
                let loading = displayPreferences.t("pages.calendar.subscription.loading", fallback: "Checking subscription\u{2026}")
                Text(loading).font(TVTheme.font(size: 12.48, css: 400)).foregroundStyle(DesignTokens.Color.textDisabled).parityLayout(text: loading, size: 12.48, weight: Int(400), color: DesignTokens.Color.textDisabled)
            case .inactive:
                let inactive = displayPreferences.t("pages.calendar.subscription.statusInactive", fallback: "No subscription link")
                Text(inactive).font(TVTheme.font(size: 12.48, css: 640)).foregroundStyle(DesignTokens.Color.textPrimary).parityLayout(text: inactive, size: 12.48, weight: Int(640), color: DesignTokens.Color.textPrimary)
                linkButton(displayPreferences.t("pages.calendar.subscription.create", fallback: "Create subscription link")) { Task { await model.createFeed() } }
            case .active:
                let active = displayPreferences.t("pages.calendar.subscription.statusActive", fallback: "Subscription link active")
                let hidden = displayPreferences.t("pages.calendar.subscription.urlHidden", fallback: "For security the link is not shown again. Regenerate it to get a new one.")
                Text(active).font(TVTheme.font(size: 12.48, css: 640)).foregroundStyle(DesignTokens.Color.textPrimary).parityLayout(text: active, size: 12.48, weight: Int(640), color: DesignTokens.Color.textPrimary)
                Text.parityWrapped(hidden)
                    .font(TVTheme.font(size: 12.48, css: 400)).foregroundStyle(DesignTokens.Color.textDisabled)
                    .parityLayout(text: hidden, size: 12.48, weight: Int(400), color: DesignTokens.Color.textDisabled)
                    .fixedSize(horizontal: false, vertical: true)
                linkButton(displayPreferences.t("pages.calendar.subscription.regenerate", fallback: "Reset link")) { Task { await model.createFeed() } }
                linkButton(displayPreferences.t("pages.calendar.subscription.revoke", fallback: "Revoke link")) { Task { await model.revokeFeed() } }
            case .created(let url):
                let qrLabel = displayPreferences.t("pages.calendar.subscription.qrLabel", fallback: "Scan to add to your phone's calendar")
                Text(qrLabel).font(TVTheme.font(size: 12.48, css: 640)).foregroundStyle(DesignTokens.Color.textPrimary).parityLayout(text: qrLabel, size: 12.48, weight: Int(640), color: DesignTokens.Color.textPrimary)
                TVLocalQRCodeImage(value: url).frame(width: 200, height: 200)
                Text(url).font(TVTheme.mono(size: 10, css: 500)).foregroundStyle(DesignTokens.Color.textSecondary)
                    .fixedSize(horizontal: false, vertical: true)
            case .unsupported:
                let unsupported = displayPreferences.t("pages.calendar.link.errorUnsupported", fallback: "This server does not offer calendar links.")
                Text(unsupported).font(TVTheme.font(size: 12.48, css: 400)).foregroundStyle(DesignTokens.Color.textDisabled).parityLayout(text: unsupported, size: 12.48, weight: Int(400), color: DesignTokens.Color.textDisabled)
            case .failed(let message):
                Text(message).font(TVTheme.font(size: 12.48, css: 400)).foregroundStyle(DesignTokens.Color.stateError).parityLayout(text: message, size: 12.48, weight: Int(400), color: DesignTokens.Color.stateError)
            }
        }
        .frame(width: 268, alignment: .leading)
    }

    private func linkButton(_ label: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Text(label)
                .font(TVTheme.font(size: 12.48, css: 720))
                .foregroundStyle(DesignTokens.Color.textSecondary)
                .parityLayout(text: label, size: 12.48, weight: Int(720), color: DesignTokens.Color.textSecondary)
                .frame(width: 268, height: 50)
                .background(Capsule().fill(DesignTokens.Color.backgroundElevated))
                .overlay(Capsule().stroke(DesignTokens.Stage.line.opacity(0.35), lineWidth: 1))
        }
        .buttonStyle(TVRingButtonStyle(cornerRadius: 25))
        .focusEffectDisabled()
    }

    private static func episodeCode(_ entry: CalendarEntry) -> String? {
        guard let season = entry.seasonNumber, let episode = entry.episodeNumber else { return nil }
        return String(format: "S%02dE%02d", season, episode)
    }

    private func releaseLabel(_ entry: CalendarEntry) -> String {
        switch entry.releaseType {
        case "air": return displayPreferences.t("pages.calendar.releaseAir", fallback: "Airs")
        case "cinema": return displayPreferences.t("pages.calendar.releaseCinema", fallback: "In cinemas")
        case "digital": return displayPreferences.t("pages.calendar.releaseDigital", fallback: "Digital release")
        case "physical": return displayPreferences.t("pages.calendar.releasePhysical", fallback: "Physical release")
        default: return displayPreferences.t("pages.calendar.releaseGeneric", fallback: "Release")
        }
    }

    private func kindLabel(_ entry: CalendarEntry) -> String {
        switch entry.mediaKind {
        case "episode": return displayPreferences.t("pages.calendar.kindEpisode", fallback: "Episodes")
        case "movie": return displayPreferences.t("pages.calendar.kindMovie", fallback: "Movies")
        case "album": return displayPreferences.t("pages.calendar.kindAlbum", fallback: "Albums")
        case "book": return displayPreferences.t("pages.calendar.kindBook", fallback: "Books")
        default: return entry.mediaKind.capitalized
        }
    }

    /// Web agenda details panel (`ItemDetails`, stage): kicker, the big title, code and release time, the status pill
    /// and the server's actions.
    private func agendaDetail(_ entry: CalendarEntry, item: CalendarItem, today: String, model: CalendarViewModel) -> some View {
        let title = Self.title(of: item)
        let lines = max(1, TVTextWrap.lines(title, weight: TVWeb.titleWeight, size: TVWeb.titleSize, kern: TVWeb.titleTracking, width: TVWeb.titleWrapWidth).count)
        let metaY = 307.5 + TVWeb.titleLine * CGFloat(lines) + 27
        let code = item.entries.count > 1 ? "\(item.entries.count) episodes" : Self.episodeCode(entry)
        let codeLine = [code, item.entries.count > 1 ? nil : (entry.subtitle ?? "TBA")].compactMap { $0 }.joined(separator: " \u{00B7} ")
        let when = entry.releaseAt.map { Self.formatFullDateTime($0, locale: displayPreferences.locale) }
            ?? CalendarDays.displayDate(entry.date).map { Self.format($0, "EEEE, d MMMM yyyy", locale: displayPreferences.locale) } ?? entry.date
        let soft = DesignTokens.Stage.detailsSoft
        return ZStack(alignment: .topLeading) {
            Text("\(kindLabel(entry)) \u{00B7} \(releaseLabel(entry))".uppercased())
                .font(TVTheme.font(size: TVWeb.kickerSize, css: TVWeb.detailsKickerWeight))
                .tracking(0.98)
                .foregroundStyle(DesignTokens.Stage.brandInk)
                .parityLayout(text: "\(kindLabel(entry)) \u{00B7} \(releaseLabel(entry))".uppercased(), size: TVWeb.kickerSize, weight: Int(TVWeb.detailsKickerWeight), color: DesignTokens.Stage.brandInk, tracking: 0.98)
                .placed(x: 153.6, y: 263.2, w: 455, h: 18.4)
            TVHeroTitle(title: title, role: "text")
                .placed(x: 153.6, y: 307.5, w: TVWeb.titleWrapWidth, h: TVWeb.titleLine * CGFloat(lines), alignment: .topLeading)
            HStack(spacing: 12.8) {
                Text(codeLine)
                    .parityLayout(text: codeLine, size: TVWeb.detailsMetaSize, weight: Int(TVWeb.detailsTextWeight), color: soft)
                Text(when)
                    .parityLayout(text: when, size: TVWeb.detailsMetaSize, weight: Int(TVWeb.detailsTextWeight), color: soft)
            }
            .font(TVTheme.font(size: TVWeb.detailsMetaSize, css: TVWeb.detailsTextWeight))
            .foregroundStyle(soft)
            .placed(x: 153.6, y: metaY, h: 19.6)
            TVStatusPill(tone: Self.tone(of: item, today: today))
                .placed(x: 153.6, y: metaY + 36.9, h: 26.6)
            if let overview = entry.overview, !overview.isEmpty {
                Text(overview)
                    .font(TVTheme.font(size: TVWeb.detailsOverviewSize, css: TVWeb.detailsTextWeight))
                    .foregroundStyle(soft)
                    .parityLayout(text: overview, size: TVWeb.detailsOverviewSize, weight: Int(TVWeb.detailsTextWeight), color: soft)
                    .placed(x: 153.6, y: metaY + 86, w: 455, h: 19)
            }
            actionButtons(entry, model: model, y: metaY + (entry.overview?.isEmpty == false ? 130.6 : 87.2))
        }
    }

    /// The server's actions for the entry, rendered as given (`CalendarAction`: enabled, reason, active). A server
    /// without computed actions gets the earlier behaviour: open when the title is in the catalogue, else request
    /// and watchlist.
    private func actionButtons(_ entry: CalendarEntry, model: CalendarViewModel, y: CGFloat) -> some View {
        var plan: [(label: String, width: CGFloat, primary: Bool, enabled: Bool, kind: String)] = []
        var hints: [String] = []
        let play = entry.action(.play) ?? entry.action(.resume)
        if let play, play.enabled {
            let resume = play.kind == .resume
            plan.append((resume ? displayPreferences.t("pages.workDetail.resumeSeries", fallback: "Resume") : displayPreferences.t("components.player.controls.play", fallback: "Play"), resume ? 96 : 72, true, true, resume ? "resume" : "play"))
        }
        let open = entry.actions.isEmpty ? (entry.workID != nil ? CalendarAction(action: "open") : nil) : entry.action(.open)
        let hasOpen = open?.enabled == true
        if hasOpen {
            let label = entry.mediaKind == "episode" ? displayPreferences.t("pages.calendar.openSeries", fallback: "Open series") : displayPreferences.t("pages.calendar.open", fallback: "Open")
            plan.append((label, entry.mediaKind == "episode" ? 123.1 : 72, plan.isEmpty, true, "open"))
        }
        if !hasOpen, plan.isEmpty { hints.append("This title is not in your catalogue yet.") }
        let request = entry.actions.isEmpty ? (hasOpen ? nil : CalendarAction(action: "request")) : entry.action(.request)
        if let request {
            if request.active {
                plan.append((displayPreferences.t("pages.calendar.pillRequested", fallback: "Requested"), 118, false, false, "requested"))
            } else {
                plan.append(("Request", 96, plan.isEmpty, request.enabled, "request"))
                if !request.enabled, let reason = request.reason { hints.append(reason) }
            }
        }
        let watchlist = entry.actions.isEmpty ? (hasOpen ? nil : CalendarAction(action: "watchlist")) : entry.action(.watchlist)
        if let watchlist {
            if watchlist.enabled {
                plan.append((watchlist.active ? "\u{2212}  \(displayPreferences.t("discovery.watchlist.remove", fallback: "Remove from watchlist"))" : "+  \(displayPreferences.t("discovery.watchlist.add", fallback: "Add to watchlist"))", watchlist.active ? 215 : 179.3, false, true, "watchlist"))
            } else if let reason = watchlist.reason {
                hints.append(reason)
            }
        }
        var x: CGFloat = 153.6
        var placed: [(String, CGFloat, CGFloat, Bool, Bool, String)] = []
        for item in plan {
            placed.append((item.label, x, item.width, item.primary, item.enabled, item.kind))
            x += item.width + 9.6
        }
        return ZStack(alignment: .topLeading) {
            ForEach(Array(placed.enumerated()), id: \.offset) { _, item in
                button(item.0, kind: item.5, entry: entry, model: model, x: item.1, width: item.2, primary: item.3, enabled: item.4, y: y)
            }
            ForEach(Array(hints.enumerated()), id: \.offset) { index, hint in
                Text(hint)
                    .font(TVTheme.font(size: 12.48, css: 400))
                    .foregroundStyle(DesignTokens.Stage.inkMuted)
                    .parityLayout(text: hint, size: 12.48, weight: Int(400), color: DesignTokens.Stage.inkMuted)
                    .placed(x: 153.6, y: y + 58 + 14 + CGFloat(index) * 24, w: 570, h: 18.7)
            }
        }
    }

    /// One of the server's actions for the entry, doing what it says: Play and Resume open the player, Open the title's page,
    /// Request and the watchlist entry call the server and then refresh the window.
    @ViewBuilder
    private func button(_ label: String, kind: String, entry: CalendarEntry, model: CalendarViewModel, x: CGFloat, width: CGFloat, primary: Bool, enabled: Bool, y: CGFloat) -> some View {
        // Web: a leading "+" / minus glyph is its own run, 9.6 pt before the label; the control is named by the label alone.
        let ink = primary ? DesignTokens.Stage.onAccent : DesignTokens.Color.textSecondary
        let weight = Int(primary ? 720 : 900)
        let glyph: String? = (label.hasPrefix("+  ") || label.hasPrefix("\u{2212}  ")) ? String(label.prefix(1)) : nil
        let name = glyph == nil ? label : String(label.dropFirst(3))
        let face = HStack(spacing: 9.6) {
            if let glyph {
                Text(glyph)
                    .font(TVTheme.font(size: 14.72, css: 720))
                    .foregroundStyle(ink)
                    .parityLayout(text: glyph, size: 14.72, weight: 720, color: ink)
            }
            Text(name)
                .font(TVTheme.font(size: 14.72, css: primary ? 720 : 900))
                .foregroundStyle(ink)
                .parityLayout(text: name, size: 14.72, weight: weight, color: ink)
        }
        .frame(width: width, height: 58)
        .parityBox("button", text: name, radius: 29, fill: primary ? DesignTokens.Stage.accent : DesignTokens.Color.backgroundElevated, opacity: enabled ? 1 : 0.5)
        .background(
            Capsule()
                .fill(primary ? DesignTokens.Stage.accent : DesignTokens.Color.backgroundElevated)
                .overlay(Capsule().stroke(DesignTokens.Stage.inkMuted.opacity(primary ? 0 : 0.35), lineWidth: 1))
        )
        let playTarget = (entry.action(.play) ?? entry.action(.resume))?.mediaFileID
        let openTarget = entry.action(.open)?.workID ?? entry.workID
        Group {
            if kind == "play" || kind == "resume", let playTarget {
                NavigationLink {
                    TVPlayerView(mediaFileID: playTarget, title: entry.title, apiClient: environment.apiClient, suggestionsWorkID: entry.workID)
                } label: { face }
            } else if kind == "open", let openTarget {
                NavigationLink { TVWorkDetailLoader(workID: openTarget) } label: { face }
            } else {
                Button { perform(kind, entry: entry, model: model) } label: { face }
                    .disabled(!enabled)
            }
        }
        .buttonStyle(TVFocusableCardButtonStyle())
        .focusEffectDisabled()
        .accessibilityLabel(name)
        .parityOpacity(enabled ? 1 : 0.5)
        .placed(x: x, y: y, w: width, h: 58)
    }

    /// The server-side actions: request the title, add it to or remove it from the watchlist. The window is refreshed so the
    /// button shows the state the server now reports.
    private func perform(_ kind: String, entry: CalendarEntry, model: CalendarViewModel) {
        guard let snapshot = entry.snapshot else { return }
        let transport = environment.apiClient
        Task {
            switch kind {
            case "request":
                _ = try? await RequestsClient(transport: transport).request(snapshot)
            case "watchlist":
                let client = WatchlistClient(transport: transport)
                if entry.action(.watchlist)?.active == true {
                    if let resolved = try? await client.resolve(snapshot) { try? await client.remove(titleKey: resolved.title.titleKey) }
                } else {
                    _ = try? await client.add(snapshot)
                }
            default:
                break
            }
            await model.refresh()
        }
    }

    private static func title(of item: CalendarItem) -> String {
        switch item {
        case .single(let entry): return entry.title
        case .series(_, let title, _, _): return title
        }
    }

    static func format(_ date: Date, _ pattern: String, locale: Locale = Locale(identifier: "en_GB")) -> String {
        let f = DateFormatter()
        f.locale = locale
        f.timeZone = TVParityLaunch.isLive ? TimeZone(identifier: "UTC") : .current
        f.dateFormat = pattern
        return f.string(from: date)
    }

    static func formatFullDateTime(_ date: Date, locale: Locale) -> String {
        let f = DateFormatter()
        f.locale = locale
        f.timeZone = TVParityLaunch.isLive ? TimeZone(identifier: "UTC") : .current
        f.dateStyle = .full
        f.timeStyle = .short
        return f.string(from: date)
    }

    static func weekdayHeaders(locale: Locale, pinnedMonday: Bool) -> [String] {
        var calendar = Calendar(identifier: .gregorian)
        calendar.locale = locale
        let firstWeekday = pinnedMonday ? 2 : calendar.firstWeekday
        let f = DateFormatter()
        f.locale = locale
        let symbols = f.shortStandaloneWeekdaySymbols ?? f.shortWeekdaySymbols ?? ["Sun", "Mon", "Tue", "Wed", "Thu", "Fri", "Sat"]
        guard symbols.count == 7 else { return symbols }
        let startIndex = (firstWeekday - 1 + 7) % 7
        return Array(symbols[startIndex...] + symbols[..<startIndex])
    }

    @ViewBuilder
    private func posterView(_ entry: CalendarEntry?) -> some View {
        ZStack {
            DesignTokens.Color.backgroundRaised
            if let id = entry?.workID {
                TVAuthedImage(load: {
                    try await environment.apiClient.fetchArtwork(workID: id, kind: .poster)
                }) { Color.clear }
            }
        }
    }

    /// A shell action column tile (web `.page-filters-button`): the shared TVHeaderPill as a focusable button.
    private func pill(_ label: String, symbol: String, slot: Int, focusId: String? = nil, isFilters: Bool = false, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            TVHeaderPill(label: label, symbol: symbol, width: TVShellActionColumn.width)
        }
        .buttonStyle(TVRingButtonStyle(cornerRadius: 14))
        .focusEffectDisabled()
        .disabled(TVParityLaunch.frozen)
        #if os(macOS)
        .environment(\.macFocusName, isFilters ? "calendar-filters" : nil)
        #endif
        #if !os(macOS)
        .focused($focusedEntry, equals: focusId ?? "calendar-pill-\(label)")
        #endif
        .placed(x: TVShellActionColumn.x, y: TVShellActionColumn.y(slot: slot), w: TVShellActionColumn.width, h: TVHeaderPill.height)
    }
}
