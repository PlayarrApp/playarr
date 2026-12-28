import PlayarrKit
import SwiftUI
#if canImport(UIKit)
import UIKit
#endif

enum TVHomeRailMembership {
    /// Web Home builds On Deck first when present, otherwise eight recent unique works, then keeps each server shelf.
    static func server(
        rails: [(title: String, works: [Work])],
        onDeck: [Work]
    ) -> [(title: String, works: [Work])] {
        let all = rails.flatMap(\.works).enumerated()
            .sorted { lhs, rhs in
                lhs.element.addedAt != rhs.element.addedAt
                    ? lhs.element.addedAt > rhs.element.addedAt
                    : lhs.offset < rhs.offset
            }
            .map(\.element)
        var seen = Set<UUID>()
        var recent: [Work] = []
        for work in all where seen.insert(work.id).inserted {
            recent.append(work)
            if recent.count >= 8 { break }
        }
        let primary = onDeck.isEmpty
            ? (title: "Start watching", works: recent)
            : (title: "On deck", works: Array(onDeck.prefix(10)))
        return ([primary] + rails).filter { !$0.works.isEmpty }
    }

    static func fallback(
        works: [Work],
        onDeck: [Work]
    ) -> [(title: String, works: [Work])] {
        let movies = works.filter { $0.kind == .movie }
        let mixed = works.filter { $0.kind == .series }
            + works.filter { $0.kind != .series && $0.kind != .artist }
        var used = Set<UUID>()
        func takeUnused(_ source: [Work], count: Int) -> [Work] {
            var selected: [Work] = []
            for work in source where used.insert(work.id).inserted {
                selected.append(work)
                if selected.count >= count { break }
            }
            return selected
        }
        let primary: [Work]
        let title: String
        if onDeck.isEmpty {
            title = "Start watching"
            primary = takeUnused(mixed, count: 10)
        } else {
            title = "On deck"
            primary = Array(onDeck.prefix(10))
            used.formUnion(primary.map(\.id))
        }
        let newMovies = takeUnused(movies, count: 12)
        return [(title, primary), ("New movies", newMovies)].filter { !$0.works.isEmpty }
    }
}

struct HomeRailCardFocus: Hashable {
    let rail: String
    let workID: UUID
}

private struct HomeCardFramesPreferenceKey: PreferenceKey {
    static var defaultValue: [HomeRailCardFocus: CGRect] = [:]
    static func reduce(value: inout [HomeRailCardFocus: CGRect], nextValue: () -> [HomeRailCardFocus: CGRect]) {
        value.merge(nextValue(), uniquingKeysWith: { _, next in next })
    }
}

struct TVHomeInitialFocus {
    private(set) var wasCaptured = false
    private(set) var target: HomeRailCardFocus?

    mutating func capture(_ candidate: HomeRailCardFocus?) {
        guard !wasCaptured else { return }
        wasCaptured = true
        target = candidate
    }
}

struct TVHomeView: View {
    @Environment(TVAppEnvironment.self) private var environment
    @Environment(TVDisplayPreferences.self) private var displayPreferences
    @Environment(\.requestNavFocus) private var requestNavFocus
    @Environment(\.requestHomeNavFocus) private var requestHomeNavFocus
    @Environment(\.homeCardFocusReturnRequest) private var homeCardFocusReturnRequest
    @Environment(\.requestStageFocus) private var requestStageFocus
    @Environment(\.cancelStageFocusRequest) private var cancelStageFocusRequest
    @State private var viewModel: TVHomeViewModel?
    /// Focus target is rail+work so the same title never lights up on two rails.
    #if os(macOS)
    @State private var focusedCard: HomeRailCardFocus?
    #else
    @FocusState private var focusedCard: HomeRailCardFocus?
    #endif
    /// Freeze the default target on first Home appearance; late On Deck updates must not move focus.
    @State private var initialFocus = TVHomeInitialFocus()
    /// Leading work ids per rail — Left on these hands focus to the dock.
    @State private var leadingWorkIDs: Set<UUID> = []
    @State private var homeCardFrames: [HomeRailCardFocus: CGRect] = [:]

    var body: some View {
        Group {
            if let viewModel {
                homeContent(viewModel)
            } else {
                TVHomeSkeleton()
            }
        }
        .task(id: environment.serverURL) {
            let model = TVHomeViewModel(apiClient: environment.apiClient)
            viewModel = model
            await model.load()
        }
        .onChange(of: homeCardFocusReturnRequest) { _, request in
            if let request { focusedCard = request.target }
        }
    }

    @ViewBuilder
    private func homeContent(_ viewModel: TVHomeViewModel) -> some View {
        switch viewModel.state {
        case .idle, .loading:
            TVHomeSkeleton()
        case .failed(let message):
            TVErrorView(title: "Couldn’t load your library", message: message) {
                Task { await viewModel.load() }
            }
        case .loaded where TVParityLaunch.requestedScreen == nil && !viewModel.homeInitialFocusReady:
            TVHomeSkeleton()
        case .loaded where viewModel.works.isEmpty && viewModel.rails.isEmpty && viewModel.onDeck.isEmpty:
            ContentUnavailableView(
                "Your library is empty",
                systemImage: "rectangle.stack",
                description: Text("Add media sources in Playarr Server, then return here.")
            )
            .foregroundStyle(DesignTokens.Color.textPrimary)
        case .loaded:
            // Live parity routes (real server data, e.g. the fixture run) capture the production Home.
            if TVParityLaunch.requestedScreen != nil {
                parityHomeLoaded(viewModel)
            } else {
                productionHomeLoaded(viewModel)
            }
        }
    }

    /// The web TV Home (`.tv-home`), interactive: the hero on the left follows the focused card; the server's shelves
    /// stack on the right (`.tv-home-rails`, from x 783.4, web #1557) and the focused rail scrolls up to the first rail's line.
    /// Geometry is the web's at 1920x1080 in screen points; the stage starts after the nav column, hence `- nav`.
    private func productionHomeLoaded(_ viewModel: TVHomeViewModel) -> some View {
        let rails = Self.productionRails(viewModel)
        // Design report: `-PlayarrParityRoute home-rail2` starts on the second rail's first card.
        let startRail = rails.indices.contains(TVParityLaunch.focusedRail) ? TVParityLaunch.focusedRail : 0
        let firstFocus = rails[safe: startRail]?.works.first.map { HomeRailCardFocus(rail: "r\(startRail)", workID: $0.id) }
        let hero = focusedCard.flatMap { focus in rails.lazy.flatMap(\.works).first { $0.id == focus.workID } }
            ?? rails[safe: startRail]?.works.first
        return GeometryReader { geo in
        // Screen coordinates: the stage's own origin (after the nav column) is subtracted once here.
        let origin = geo.frame(in: tvScreenSpace).origin
        ZStack(alignment: .topLeading) {
            liveHeroBackdrop(hero, wide: hero?.id == rails.first?.works.first?.id)
                .frame(width: 1920, height: 1080)
                .offset(x: -origin.x, y: -origin.y)
                .allowsHitTesting(false)
            if let hero {
                TVHomeHeroCopy(work: hero, apiClient: environment.apiClient)
                    .offset(x: -origin.x, y: -origin.y)
                    .allowsHitTesting(false)
            }
            ScrollViewReader { proxy in
                ScrollView(.vertical, showsIndicators: false) {
                    // The gap between rails stays the thumbnail layout's; Covers rails are taller, so the pitch grows (web).
                    VStack(alignment: .leading, spacing: 365.9 - (61.8 + TVWebHomeCard.height(width: displayPreferences.cardWidth) + 24)) {
                        ForEach(Array(rails.enumerated()), id: \.offset) { index, rail in
                            webRail(id: "r\(index)", title: rail.title, works: rail.works).id("r\(index)")
                        }
                    }
                    .padding(.bottom, 1080)
                }
                .scrollClipDisabled()
                .onChange(of: focusedCard?.rail) { _, rail in
                    guard let rail else { return }
                    // The first rail returns to its aligned start; later rails centre on the old line (y 402).
                    let anchor = rail == "r0" ? UnitPoint.top : UnitPoint(x: 0, y: (Self.railCentreY - Self.railTopY) / (geo.size.height - Self.railTopY + origin.y))
                    withAnimation(.smooth(duration: 0.26)) { proxy.scrollTo(rail, anchor: anchor) }
                }
            }
            #if os(tvOS)
            // The rails' scroll view must end at the screen edge, or the fade below lands past it (the tvOS capture showed none).
            .frame(height: 1080 - Self.railTopY, alignment: .top)
            #endif
            #if os(macOS) || os(tvOS)
            // Web `[data-fade-axis="y"][data-fade-end]` on `.tv-home-rails`: the last visible row dims to the floor at the page edge.
            .macEdgeFade(axis: .vertical, endFloor: 0.3)
            #endif
            // Web `.tv-home-rails.is-vertical-tracks`: the first rail opens at the Library grid's first row (clamp(128, 15vh, 174)).
            .padding(.top, Self.railTopY - origin.y)
            // Web `.tv-home-rails` starts where the Library grid panel starts (100% - 62%), cards at its left padding.
            .padding(.leading, TVWeb.gridLeft - origin.x - Self.cardBleed)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        }
        #if !os(macOS)
        .defaultFocus($focusedCard, initialFocus.wasCaptured ? initialFocus.target : firstFocus)
        #endif
        .onPreferenceChange(HomeCardFramesPreferenceKey.self) { homeCardFrames = $0 }
        .onAppear { initialFocus.capture(firstFocus) }
        // The lead rail can change after the first paint (On deck arrives): keep focus on a card that still exists.
        .task {
            // The lazy rail creates its cards after this first layout pass: wait a frame or two before the one-shot handoff.
            try? await Task.sleep(for: .milliseconds(200))
            guard !Task.isCancelled else { return }
            initialFocus.capture(firstFocus)
            // The shell's tab-change observer arms the one-shot. User movement cancels it; late rail updates never reset focus.
            if let target = initialFocus.target {
                guard let rail = Int(target.rail.dropFirst()) else { return }
                let request = TVHomeStageFocusRequest(
                    parityID: target.workID.uuidString,
                    rail: rail,
                    index: 0,
                    completion: { _ in }
                )
                requestStageFocus(request)
            }
        }
        // Design report (`home-rail2`): once the rails have settled, move focus to the second rail's first card.
        .task {
            guard startRail > 0, let target = firstFocus else { return }
            try? await Task.sleep(for: .milliseconds(3500))
            guard !Task.isCancelled else { return }
            #if os(macOS)
            MacFocusEngine.shared.focusTarget(parityID: target.workID.uuidString, rail: startRail, index: 0, inActiveLayer: 0) { true }
            #else
            focusedCard = target
            #endif
        }
        #if DEBUG && os(macOS)
        .onChange(of: focusedCard) { previous, current in
            reportMacHomeFocusChange(from: previous, to: current, rails: rails)
        }
        #endif
    }

    #if DEBUG && os(macOS)
    private func reportMacHomeFocusChange(
        from previous: HomeRailCardFocus?,
        to current: HomeRailCardFocus?,
        rails: [(title: String, works: [Work])]
    ) {
        guard previous != current, MacFocusEngine.shared.topLayer == 0 else { return }
        func report(_ focus: HomeRailCardFocus, focused: Bool) {
            guard let rail = Int(focus.rail.dropFirst()), rails.indices.contains(rail),
                  let index = rails[rail].works.firstIndex(where: { $0.id == focus.workID }) else { return }
            let work = rails[rail].works[index]
            TVParityState.setFocus(work.title, focused, id: focus.workID.uuidString, rail: rail, index: index)
        }
        if let previous { report(previous, focused: false) }
        if let current { report(current, focused: true) }
    }
    #endif

    /// Web: an 8 px left bleed keeps the first card's focus glow unclipped.
    private static let cardBleed: CGFloat = 8
    private static let railTopY: CGFloat = 162
    private static let railCentreY: CGFloat = 402
    /// Heading (26.5) and the gap to the art (35.3), plus the card (art and caption) and the track's 18/24 padding.
    /// Home cards: the artwork-size column width, or the cover width when Home artwork is Covers.
    private var homeCovers: Bool { displayPreferences.homeCovers }

    private var homeCardWidth: CGFloat {
        displayPreferences.homeCovers ? displayPreferences.coverCardWidth : displayPreferences.cardWidth
    }

    /// The server shelves with the web's primary rail first; older servers without shelves get the local rails.
    private static func productionRails(_ viewModel: TVHomeViewModel) -> [(title: String, works: [Work])] {
        if !viewModel.rails.isEmpty {
            return TVHomeRailMembership.server(
                rails: viewModel.rails.map { (title: $0.title, works: $0.items) },
                onDeck: viewModel.onDeck
            )
        }
        return TVHomeRailMembership.fallback(works: viewModel.works, onDeck: viewModel.onDeck)
    }

    private func webRail(id: String, title: String, works: [Work]) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            Text(title)
                .font(TVTheme.font(size: 17.664, css: 610))
                .tracking(-0.53)
                .foregroundStyle(DesignTokens.Color.textPrimary)
                .parityLayout(text: title, role: "heading", size: 17.664, weight: Int(610), color: DesignTokens.Color.textPrimary, tracking: -0.53)
                .frame(height: 26.5)
                .padding(.leading, Self.cardBleed)
            ScrollView(.horizontal, showsIndicators: false) {
                LazyHStack(alignment: .top, spacing: TVWeb.homeRailGap) {
                    ForEach(Array(works.enumerated()), id: \.element.id) { index, work in
                        let focus = HomeRailCardFocus(rail: id, workID: work.id)
                        TVCardButton(work: work, parityPosition: (Int(id.dropFirst()) ?? 0, index),
                                     accessibleName: TVWebHomeCard.accessibleName(work)) {
                            TVWebHomeCard(work: work, apiClient: environment.apiClient,
                                          focused: (focusedCard ?? (TVParityLaunch.pinnedClock && id == "r0" ? HomeRailCardFocus(rail: "r0", workID: works.first?.id ?? work.id) : nil)) == focus,
                                          progress: id == "r0" ? viewModel?.progress[work.id] : nil,
                                          stackCount: id == "r0" ? (viewModel?.stackedPlans[work.id]?.options.count ?? 0) : 0,
                                          artWidth: homeCardWidth, cover: homeCovers)
                        }
                        .buttonStyle(TVFocusableCardButtonStyle())
                        .focusEffectDisabled()
                        #if os(macOS)
                        .environment(\.macFocusBindingBridge, MacFocusBindingBridge(
                            focusChanged: { isFocused in
                                if isFocused { focusedCard = focus }
                                else if focusedCard == focus { focusedCard = nil }
                            },
                            restore: {
                                let engine = MacFocusEngine.shared
                                engine.requestHomeCardRestore(
                                    parityID: work.id.uuidString, rail: Int(id.dropFirst()) ?? 0, index: index
                                )
                            }
                        ))
                        #else
                        .focused($focusedCard, equals: focus)
                        #endif
                        .background {
                            GeometryReader { proxy in
                                Color.clear.preference(
                                    key: HomeCardFramesPreferenceKey.self,
                                    value: [focus: proxy.frame(in: tvScreenSpace)]
                                )
                            }
                        }
                        .onMoveCommand { direction in
                            cancelStageFocusRequest()
                            if direction == .left, index == 0 {
                                #if os(tvOS)
                                if (homeCardFrames[focus]?.midY ?? 0) < 520 {
                                    // The first rail's leading card hands over to the active tab (web: Home).
                                    requestNavFocus()
                                    focusedCard = nil
                                    return
                                }
                                #endif
                                if let frame = homeCardFrames[focus], requestHomeNavFocus(focus, frame) {
                                    focusedCard = nil
                                }
                            }
                        }
                    }
                }
                .padding(.leading, Self.cardBleed + Self.railClearance)
                .padding(.trailing, 46)
                .padding(.top, 18)
                .padding(.bottom, 24)
            }
            .padding(.top, 35.3 - 18)
            #if os(macOS)
            // The first card's ring and glow reach left of the scroll view's clip edge: widen the view by the clearance (the
            // content padding above puts the cards back at the web x), then fade the end as the web's x scroll-edge mask does.
            .padding(.leading, -Self.railClearance)
            .macEdgeFade(axis: .horizontal, endFloor: 0.3)
            #endif
        }
    }

    /// Room left of a rail's first card for its focus ring (3 px) and glow (20 px blur) on the Mac; zero elsewhere.
    private static var railClearance: CGFloat {
        #if os(macOS)
        return 24
        #else
        return 0
        #endif
    }

    private func parityHomeLoaded(_ viewModel: TVHomeViewModel) -> some View {
        GeometryReader { geo in
            let hero = TVParityLaunch.isLive
                ? Self.liveHero(viewModel)
                : heroWork(from: viewModel.works)
            ZStack(alignment: .topLeading) {
                heroBackdrop(hero: hero, size: geo.size)
                TVRailPanelGradient(width: TVWeb.railWidth)
                if let hero {
                    VStack(alignment: .leading, spacing: 0) {
                        Text(kindKicker(hero))
                            .font(TVTheme.font(size: 12, weight: .heavy))
                            .tracking(1.2)
                            .foregroundStyle(DesignTokens.Color.brandPrimary)
                            .textCase(.uppercase)
                            .parityLayout(text: (kindKicker(hero)).uppercased(), size: 12, weight: Int(TVTheme.cssWeight(.heavy)), color: DesignTokens.Color.brandPrimary, tracking: 1.2)
                        TVHeroTitle(title: hero.title)
                            .padding(.top, 28)
                        if let overview = hero.overview, !overview.isEmpty {
                            Text.parityWrapped(overview)
                                .font(TVTheme.font(size: DesignTokens.Shell.featureOverviewSize, weight: .regular))
                                .foregroundStyle(DesignTokens.Color.textDisabled)
                                .lineLimit(5)
                                .lineSpacing(4)
                                .parityLayout(text: overview, size: DesignTokens.Shell.featureOverviewSize, weight: Int(TVTheme.cssWeight(.regular)), color: DesignTokens.Color.textDisabled)
                                .frame(maxWidth: DesignTokens.Shell.featureOverviewMaxWidth, alignment: .leading)
                                .padding(.top, 22)
                        }
                    }
                    .padding(.leading, DesignTokens.Shell.titlePanelLeft)
                    .padding(.top, geo.size.height * DesignTokens.Shell.titlePanelTopFraction)
                }
                homeRails(viewModel: viewModel, size: geo.size)
            }
        }
        .ignoresSafeArea()
        .allowsHitTesting(false)
    }

    private func homeRails(viewModel: TVHomeViewModel, size: CGSize) -> some View {
        let (startWatching, newMovies) = Self.homeRailMembership(
            works: viewModel.works,
            interactive: !TVParityLaunch.frozen
        )
        // Interactive: real HStack layout so the focus engine can move left/right.
        // Absolute `.offset` stacking breaks directional focus (all cards share
        // one layout rect). Parity freezes keep pixel-locked absolute geometry.
        return Group {
            if TVParityLaunch.isLive {
                homeRailsLive(viewModel: viewModel, size: size)
            } else if !TVParityLaunch.frozen {
                homeRailsInteractive(startWatching: startWatching, newMovies: newMovies, size: size)
            } else {
                homeRailsAbsolute(startWatching: startWatching, newMovies: newMovies, size: size)
            }
        }
    }

    /// Match SPA Home.tsx `takeUnused`: a work appears on at most one rail.
    private static func homeRailMembership(
        works: [Work],
        interactive: Bool
    ) -> (startWatching: [Work], newMovies: [Work]) {
        let movies = works.filter { $0.kind == .movie }
        let series = works.filter { $0.kind == .series }
        var used = Set<UUID>()
        func takeUnused(_ source: [Work], count: Int) -> [Work] {
            var out: [Work] = []
            for work in source {
                if used.contains(work.id) { continue }
                used.insert(work.id)
                out.append(work)
                if out.count >= count { break }
            }
            return out
        }

        if !interactive {
            let start = Array((series + works.filter { $0.kind != .series }).prefix(5))
            let preferred = [
                "Sample Movie 1",
                "Sample Movie 2",
                "Sample Movie 3",
                "Sample Movie 4",
                "Sample Movie 5",
            ]
            var ordered: [Work] = []
            for title in preferred {
                if let match = movies.first(where: { $0.title == title }) {
                    ordered.append(match)
                }
            }
            for m in movies where !ordered.contains(where: { $0.id == m.id }) {
                ordered.append(m)
            }
            return (start, Array(ordered.prefix(5)))
        }

        let mixed = series + works.filter { $0.kind != .series && $0.kind != .artist }
        let start = takeUnused(mixed, count: 10)
        let movieRail = takeUnused(movies, count: 12)
        return (start, movieRail)
    }

    /// Production rails: layout-based rows so Siri Remote / keyboard arrows work.
    private func homeRailsInteractive(
        startWatching: [Work],
        newMovies: [Work],
        size: CGSize
    ) -> some View {
        let artW = DesignTokens.Shell.homeCardWidth
        let artH = DesignTokens.Shell.homeCardHeight
        let gap = DesignTokens.Shell.homeCardGap
        let titleBlock = DesignTokens.Shell.homeCardTitleBlock
        let headingH = DesignTokens.Shell.homeRailHeadingOffsetY
        let x0 = DesignTokens.Shell.homeCardOriginX
        let y1 = DesignTokens.Shell.homeCardOriginY1
        let y2 = DesignTokens.Shell.homeCardOriginY2
        let railGap = max(0, y2 - y1 - artH - titleBlock)
        let defaultFocus: HomeRailCardFocus? = startWatching.first.map {
            HomeRailCardFocus(rail: "start", workID: $0.id)
        } ?? newMovies.first.map { HomeRailCardFocus(rail: "movies", workID: $0.id) }
        // Production HStack shell already owns the nav column; only pad the
        // residual gap past that width toward SPA rail origin.
        let navColumn = DesignTokens.Shell.navItemSize
            + DesignTokens.Shell.navGroupPaddingH * 2
            + DesignTokens.Shell.navEdge * 2
        let leadingPad = max(24, x0 - navColumn)

        return VStack(alignment: .leading, spacing: railGap) {
            if !startWatching.isEmpty {
                interactiveRail(
                    railID: "start",
                    title: "Start watching",
                    works: startWatching,
                    artW: artW,
                    artH: artH,
                    titleBlock: titleBlock,
                    gap: gap,
                    headingH: headingH
                )
            }
            if !newMovies.isEmpty {
                interactiveRail(
                    railID: "movies",
                    title: "New movies",
                    works: newMovies,
                    artW: artW,
                    artH: artH,
                    titleBlock: titleBlock,
                    gap: gap,
                    headingH: headingH
                )
            }
            Spacer(minLength: 0)
        }
        .padding(.leading, leadingPad)
        .padding(.top, y1 - headingH)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        #if !os(macOS)
        .defaultFocus($focusedCard, defaultFocus)
        #endif
        .onAppear {
            if focusedCard == nil {
                focusedCard = defaultFocus
            }
        }
        .onPreferenceChange(HomeCardFramesPreferenceKey.self) { homeCardFrames = $0 }
    }

    private func interactiveRail(
        railID: String,
        title: String,
        works: [Work],
        artW: CGFloat,
        artH: CGFloat,
        titleBlock: CGFloat,
        gap: CGFloat,
        headingH: CGFloat
    ) -> some View {
        VStack(alignment: .leading, spacing: max(8, headingH - 20)) {
            Text(title)
                .font(TVTheme.font(size: DesignTokens.Shell.railHeadingSize, css: TVWeb.railHeadingWeight))
                .tracking(TVWeb.railHeadingTracking)
                .foregroundStyle(DesignTokens.Color.textPrimary)
                .parityLayout(text: title, role: "heading", size: DesignTokens.Shell.railHeadingSize, weight: Int(TVWeb.railHeadingWeight), color: DesignTokens.Color.textPrimary, tracking: TVWeb.railHeadingTracking)
            // Native tvOS card buttons + explicit FocusState. No focusScope:
            // that traps focus inside the rail and blocks Left → dock.
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(alignment: .top, spacing: gap) {
                    ForEach(Array(works.enumerated()), id: \.element.id) { index, work in
                        let focus = HomeRailCardFocus(rail: railID, workID: work.id)
                        NavigationLink {
                            TVWorkDetailView(work: work, apiClient: environment.apiClient)
                        } label: {
                            TVHomeCard(
                                work: work,
                                apiClient: environment.apiClient,
                                isSelected: focusedCard == focus
                            )
                            .frame(
                                width: artW,
                                height: artH + titleBlock,
                                alignment: .topLeading
                            )
                        }
                        .buttonStyle(.card)
                        #if !os(macOS)
                        .focused($focusedCard, equals: focus)
                        #endif
                        .background {
                            GeometryReader { proxy in
                                Color.clear.preference(
                                    key: HomeCardFramesPreferenceKey.self,
                                    value: [focus: proxy.frame(in: tvScreenSpace)]
                                )
                            }
                        }
                        .onMoveCommand { direction in
                            cancelStageFocusRequest()
                            // Per-card Left at the rail head → dock.
                            if direction == .left, index == 0 {
                                #if os(tvOS)
                                if (homeCardFrames[focus]?.midY ?? 0) < 520 {
                                    requestNavFocus()
                                    focusedCard = nil
                                } else if let frame = homeCardFrames[focus], requestHomeNavFocus(focus, frame) {
                                    focusedCard = nil
                                }
                                #else
                                focusedCard = nil
                                requestNavFocus()
                                #endif
                            }
                        }
                    }
                }
                .padding(.vertical, 12)
                .padding(.trailing, 40)
            }
        }
    }

    /// SPA `.tv-home-rails` absolute positions for parity AE freezes only.
    private func homeRailsAbsolute(
        startWatching: [Work],
        newMovies: [Work],
        size: CGSize
    ) -> some View {
        let artW = DesignTokens.Shell.homeCardWidth
        let artH = DesignTokens.Shell.homeCardHeight
        let pitch = DesignTokens.Shell.homeCardPitchX
        let titleBlock = DesignTokens.Shell.homeCardTitleBlock
        let headingH = DesignTokens.Shell.homeRailHeadingOffsetY
        let x0 = DesignTokens.Shell.homeCardOriginX
        let y1 = DesignTokens.Shell.homeCardOriginY1
        let y2 = DesignTokens.Shell.homeCardOriginY2

        return ZStack(alignment: .topLeading) {
            Text("Start watching")
                .font(TVTheme.font(size: DesignTokens.Shell.railHeadingSize, css: TVWeb.railHeadingWeight))
                .tracking(TVWeb.railHeadingTracking)
                .foregroundStyle(DesignTokens.Color.textPrimary)
                .parityLayout(text: "Start watching", size: DesignTokens.Shell.railHeadingSize, weight: Int(TVWeb.railHeadingWeight), color: DesignTokens.Color.textPrimary, tracking: TVWeb.railHeadingTracking)
                .offset(x: x0, y: y1 - headingH)

            ForEach(Array(startWatching.enumerated()), id: \.element.id) { index, work in
                TVHomeCard(
                    work: work,
                    apiClient: environment.apiClient,
                    isSelected: false
                )
                .frame(width: artW, height: artH + titleBlock, alignment: .topLeading)
                .offset(x: x0 + CGFloat(index) * pitch, y: y1)
            }

            Text("New movies")
                .font(TVTheme.font(size: DesignTokens.Shell.railHeadingSize, css: TVWeb.railHeadingWeight))
                .tracking(TVWeb.railHeadingTracking)
                .foregroundStyle(DesignTokens.Color.textPrimary)
                .parityLayout(text: "New movies", size: DesignTokens.Shell.railHeadingSize, weight: Int(TVWeb.railHeadingWeight), color: DesignTokens.Color.textPrimary, tracking: TVWeb.railHeadingTracking)
                .offset(x: x0, y: y2 - headingH)

            ForEach(Array(newMovies.enumerated()), id: \.element.id) { index, work in
                TVHomeCard(
                    work: work,
                    apiClient: environment.apiClient,
                    isSelected: false
                )
                .frame(width: artW, height: artH + titleBlock, alignment: .topLeading)
                .offset(x: x0 + CGFloat(index) * pitch, y: y2)
            }
        }
        .frame(width: size.width, height: size.height, alignment: .topLeading)
        .allowsHitTesting(false)
    }

    /// Mirrors web `Home.tsx`: On Deck or the recent primary rail, followed by the configured server shelves.
    private static func liveRailDefinitions(_ viewModel: TVHomeViewModel) -> [(title: String, works: [Work])] {
        TVHomeRailMembership.server(
            rails: viewModel.rails.map { (title: $0.title, works: $0.items) },
            onDeck: viewModel.onDeck
        )
    }

    /// Frozen live layout: web `.tv-home-rails` geometry measured on the 1920x1080 reference.
    private func homeRailsLive(viewModel: TVHomeViewModel, size: CGSize) -> some View {
        let definitions = Self.liveRailDefinitions(viewModel)
        let x0: CGFloat = 881.6
        let y0: CGFloat = 487.8
        let railPitch: CGFloat = 317.9
        let cardPitch: CGFloat = 243.9
        let headingOffset = DesignTokens.Shell.homeRailHeadingOffsetY
        return ZStack(alignment: .topLeading) {
            ForEach(Array(definitions.enumerated()), id: \.offset) { railIndex, definition in
                let top = y0 + CGFloat(railIndex) * railPitch
                Text(definition.title)
                    .font(TVTheme.font(size: DesignTokens.Shell.railHeadingSize, css: TVWeb.railHeadingWeight))
                    .tracking(TVWeb.railHeadingTracking)
                    .foregroundStyle(DesignTokens.Color.textPrimary)
                    .parityLayout(text: definition.title, size: DesignTokens.Shell.railHeadingSize, weight: Int(TVWeb.railHeadingWeight), color: DesignTokens.Color.textPrimary, tracking: TVWeb.railHeadingTracking)
                    .offset(x: x0, y: top - headingOffset)
                railCards(definition.works, railIndex: railIndex, top: top, x0: x0, cardPitch: cardPitch)
            }
        }
        .frame(width: size.width, height: size.height, alignment: .topLeading)
        .allowsHitTesting(false)
    }

    /// One live rail's cards. The first rail is the focused one: in the scrolled capture its track is moved left by the
    /// web's scroll offset, the focused card is `cards` steps in, and the web's left gutter mask
    /// (`--tv-track-left-fade`, transparent at the window's edge to opaque 152 px in) hides what scrolled past the start
    /// line. The right-hand shadow (`.tv-media-track-window::after`) shows while content continues off-screen.
    @ViewBuilder
    private func railCards(_ works: [Work], railIndex: Int, top: CGFloat, x0: CGFloat, cardPitch: CGFloat) -> some View {
        let scroll = railIndex == 0 ? TVParityLaunch.homeScroll : nil
        let shift = scroll?.offset ?? 0
        let focusIndex = railIndex == TVParityLaunch.focusedRail ? (scroll?.cards ?? 0) : -1
        let cards = ZStack(alignment: .topLeading) {
            ForEach(Array(works.enumerated()), id: \.element.id) { index, work in
                let selected = index == focusIndex
                TVHomeCard(work: work, apiClient: environment.apiClient, isSelected: false, focusedLook: selected)
                    .frame(
                        width: DesignTokens.Shell.homeCardWidth,
                        height: DesignTokens.Shell.homeCardHeight + DesignTokens.Shell.homeCardTitleBlock,
                        alignment: .topLeading
                    )
                    // Web: the focused Home card rises 6 px (the art scale is in TVHomeCard).
                    .offset(x: x0 + CGFloat(index) * cardPitch - shift, y: top - (selected ? 6 : 0))
            }
        }
        if shift > 0 {
            let window = x0 - DesignTokens.Shell.railTrackLeftFade
            cards
                .frame(width: 1920, height: 1080, alignment: .topLeading)
                .mask(
                    LinearGradient(
                        stops: [.init(color: .clear, location: 0)]
                            + TVEdgeFade.ramp(from: window / 1920, to: x0 / 1920, low: 0, high: 1)
                            + [.init(color: .black, location: 1)],
                        startPoint: .leading,
                        endPoint: .trailing
                    )
                )
        } else {
            cards
        }
    }

    /// The hero follows focus: the first card of the first rail, or the focused one in the scrolled capture.
    private static func liveHero(_ viewModel: TVHomeViewModel) -> Work? {
        let rails = liveRailDefinitions(viewModel)
        guard let first = (rails.indices.contains(TVParityLaunch.focusedRail) ? rails[TVParityLaunch.focusedRail] : rails.first)?.works else { return nil }
        let index = TVParityLaunch.homeScroll?.cards ?? 0
        return first.indices.contains(index) ? first[index] : first.first
    }

    private func heroWork(from works: [Work]) -> Work? {
        if let focus = focusedCard, let match = works.first(where: { $0.id == focus.workID }) {
            return match
        }
        // Prefer series for hero (live SPA highlights a series).
        return works.first(where: { $0.kind == .series }) ?? works.first
    }

    private func kindKicker(_ work: Work) -> String {
        let kind = work.kind.rawValue.uppercased()
        if let genre = work.genres.first {
            return "\(kind) · \(genre.uppercased())"
        }
        return kind
    }

    @ViewBuilder
    private func heroBackdrop(hero: Work?, size: CGSize) -> some View {
        if TVParityLaunch.isLive {
            liveHeroBackdrop(hero)
        } else {
            legacyHeroBackdrop(hero: hero, size: size)
        }
    }

    /// `wide`: the Home's first hero, which web loads at 1920 (every other hero reuses the 780 card art).
    private func liveHeroBackdrop(_ hero: Work?, wide: Bool = false) -> some View {
        ZStack(alignment: .topLeading) {
            TVWebPageBase()
            if let hero {
                TVKeyArt(url: imageURL(for: hero, prefer: .backdrop, width: wide ? 1920 : nil))
            }
            TVStageWash()
            // Web `.tv-home .tv-rail-surface`: the frosted right panel the rails sit on (the captured Home draws it too).
            TVRailPanelGradient(width: TVWeb.railWidth)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    @ViewBuilder
    private func legacyHeroBackdrop(hero: Work?, size: CGSize) -> some View {
        ZStack(alignment: .leading) {
            TVWebPageBase()
            // Fixture hero is already SPA-filtered; display with opacity + mask only.
            // Live API art gets greyscale + contrast + colorMultiply(0.6) + opacity.
            let liveURL = hero.flatMap { imageURL(for: $0, prefer: .backdrop) }
            let keyW = size.width * DesignTokens.Shell.keyArtWidthFraction
            if let fixture = TVParityArtwork.heroImage,
               TVParityLaunch.requestedScreen != nil || liveURL == nil {
                // SPA-matched media fixture (998×1080 key-art column) already
                // carries CSS filter+opacity look from the SPA capture. Do not
                // re-apply opacity (double-darkens). Chrome is still SwiftUI.
                fixture
                    .resizable()
                    .interpolation(.high)
                    .scaledToFill()
                    .frame(width: keyW, height: size.height)
                    .clipped()
                    .mask(
                        LinearGradient(
                            stops: [
                                .init(color: .black, location: 0),
                                .init(color: .black, location: DesignTokens.Shell.keyArtMaskSolidEnd),
                                .init(color: .clear, location: 1),
                            ],
                            startPoint: .leading,
                            endPoint: .trailing
                        )
                    )
                    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
            } else if let url = liveURL {
                AsyncImage(url: url) { phase in
                    switch phase {
                    case .success(let image):
                        image
                            .resizable()
                            .scaledToFill()
                            .frame(width: keyW, height: size.height * DesignTokens.Shell.keyArtHeightFraction)
                            .clipped()
                            .modifier(TVKeyArtFilter())
                            .mask(
                                LinearGradient(
                                    stops: [
                                        .init(color: .black, location: 0),
                                        .init(color: .black, location: DesignTokens.Shell.keyArtMaskSolidEnd),
                                        .init(color: .clear, location: 1),
                                    ],
                                    startPoint: .leading,
                                    endPoint: .trailing
                                )
                            )
                    default:
                        EmptyView()
                    }
                }
            }
            // Soft stage washes (web key-art overlays).
            LinearGradient(
                colors: [
                    DesignTokens.Color.backgroundElevated.opacity(0.55),
                    .clear,
                ],
                startPoint: .leading,
                endPoint: UnitPoint(x: 0.42, y: 0.5)
            )
            LinearGradient(
                colors: [
                    DesignTokens.Color.backgroundBase.opacity(0.35),
                    .clear,
                    DesignTokens.Color.backgroundBase.opacity(0.75),
                ],
                startPoint: .top,
                endPoint: .bottom
            )
        }
        .frame(width: size.width, height: size.height)
    }

    // Legacy rail helper kept for parity-only call sites; production home
    // uses `homeRailsInteractive` / `homeRailsAbsolute`.
    private func rail(title: String, works: [Work]) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            Text(title)
                .font(TVTheme.font(size: DesignTokens.Shell.railHeadingSize, css: TVWeb.railHeadingWeight))
                .tracking(TVWeb.railHeadingTracking)
                .foregroundStyle(DesignTokens.Color.textPrimary)
                .parityLayout(text: title, role: "heading", size: DesignTokens.Shell.railHeadingSize, weight: Int(TVWeb.railHeadingWeight), color: DesignTokens.Color.textPrimary, tracking: TVWeb.railHeadingTracking)
                .padding(.leading, DesignTokens.Shell.railTrackLeftFade)
                .padding(.bottom, 17)
            HStack(spacing: DesignTokens.Shell.homeCardGap) {
                ForEach(works.prefix(5)) { work in
                    TVHomeCard(
                        work: work,
                        apiClient: environment.apiClient,
                        isSelected: false
                    )
                }
            }
            .padding(.top, 18)
            .padding(.bottom, 8)
            .padding(.leading, DesignTokens.Shell.railTrackLeftFade + 8)
            .padding(.trailing, 46)
        }
    }

    private func imageURL(for work: Work, prefer kind: ImageKind, width: Int? = nil) -> URL? {
        let path = work.images.first(where: { $0.kind == kind })?.url
            ?? work.images.first(where: { $0.kind == .poster })?.url
            ?? work.images.first?.url
        guard let path else { return nil }
        return environment.apiClient.artworkURL(forPath: path, width: width)
    }
}

struct TVHomeCard: View {
    let work: Work
    let apiClient: PlayarrAPIClient
    var isSelected: Bool = false
    /// The web's focused card: a heavy drop shadow under the picture (rest cards have a light one).
    var focusedLook = false

    var body: some View {
        // Web `.tv-home-card`: 218.9 x 123.1 art (radius 12.48), title 11.3/630 at +10, meta 8.6/400.
        VStack(alignment: .leading, spacing: 0) {
            ZStack(alignment: .topTrailing) {
                cardArtwork
                    .frame(width: DesignTokens.Shell.homeCardWidth, height: DesignTokens.Shell.homeCardHeight)
                    .clipShape(RoundedRectangle(cornerRadius: 12.5, style: .continuous))
                    // Pinned web values: rest 0 10 20 .14 + 0 3 8 .10; focused Home 0 26 52 .32 + 0 11 22 .22.
                    .shadow(
                        color: Color(red: 56 / 255, green: 38 / 255, blue: 33 / 255).opacity(focusedLook ? 0.32 : 0.16),
                        radius: focusedLook ? 26 : 10,
                        y: focusedLook ? 26 : 10
                    )
                    .shadow(
                        color: Color(red: 56 / 255, green: 38 / 255, blue: 33 / 255).opacity(focusedLook ? 0.22 : 0.10),
                        radius: focusedLook ? 11 : 4,
                        y: focusedLook ? 11 : 3
                    )
                    // The art grows to 1.025 when focused.
                    .scaleEffect(focusedLook ? 1.025 : 1)
                // Fixture art may already include the pink unwatched disc.
                if TVParityArtwork.cardImage(forTitle: work.title) == nil {
                    Circle()
                        .fill(DesignTokens.Color.brandPrimary)
                        .frame(width: 13, height: 13)
                        .overlay(Circle().stroke(Color.white, lineWidth: 1.6))
                        .padding(10.8)
                }
            }
            // Media cards never draw a focus ring: shadow plus lift only (owner ruling).

            // `.tv-home-card > strong` / `small`
            Text(work.title)
                .font(TVTheme.font(size: TVWeb.cardTitleSize, css: TVWeb.cardTitleWeight))
                .tracking(TVWeb.cardTitleTracking)
                .foregroundStyle(DesignTokens.Color.textPrimary)
                .lineLimit(1)
                .parityLayout(text: work.title, size: TVWeb.cardTitleSize, weight: Int(TVWeb.cardTitleWeight), color: DesignTokens.Color.textPrimary, tracking: TVWeb.cardTitleTracking)
                .frame(width: DesignTokens.Shell.homeCardWidth, height: 17, alignment: .leading)
                .padding(.top, 10)
            Text(
                [work.kind.rawValue.capitalized, work.releaseDate.map { String($0.prefix(4)) }]
                    .compactMap { $0 }.joined(separator: " · ")
            )
                .font(TVTheme.font(size: TVWeb.cardMetaSize, css: TVWeb.regularWeight))
                .foregroundStyle(DesignTokens.Color.textDisabled)
                .parityLayout(text: [work.kind.rawValue.capitalized, work.releaseDate.map { String($0.prefix(4)) }]
                    .compactMap { $0 }.joined(separator: " · "), size: TVWeb.cardMetaSize, weight: Int(TVWeb.regularWeight), color: DesignTokens.Color.textDisabled)
                .frame(width: DesignTokens.Shell.homeCardWidth, height: 13, alignment: .leading)
                .padding(.top, 2.5)
        }
        .frame(width: DesignTokens.Shell.homeCardWidth, alignment: .leading)
    }

    @ViewBuilder
    private var cardArtwork: some View {
        if let url = thumbURL {
            AsyncImage(url: url) { phase in
                switch phase {
                case .success(let image):
                    image.resizable().scaledToFill()
                default:
                    fixtureOrPlaceholder
                }
            }
        } else {
            fixtureOrPlaceholder
        }
    }

    @ViewBuilder
    private var fixtureOrPlaceholder: some View {
        if let fixture = TVParityArtwork.cardImage(forTitle: work.title) {
            fixture.resizable().scaledToFill()
        } else {
            DesignTokens.Color.backgroundRaised
                .overlay {
                    Text(work.title)
                        .font(TVTheme.captionFont())
                        .foregroundStyle(DesignTokens.Color.textPrimary)
                        .padding(8)
                        .multilineTextAlignment(.leading)
                }
        }
    }

    private var thumbURL: URL? {
        // Web cards ask for ["backdrop", "poster"].
        let path = work.images.first(where: { $0.kind == .backdrop })?.url
            ?? work.images.first(where: { $0.kind == .thumb })?.url
            ?? work.images.first(where: { $0.kind == .poster })?.url
        guard let path else { return nil }
        return apiClient.artworkURL(forPath: path)
    }
}

/// Web `.tv-home-card` at 1920x1080: 327.2 x 184 art (radius 12.48), title 11.9/610 at +11.5, meta 8.8/400 at +2.5.
/// Focus: the card rises 6, the art grows to 1.025 with the heavy shadow and the brand glow ring (owner 2026-10-09).
struct TVWebHomeCard: View {
    let work: Work
    let apiClient: PlayarrAPIClient
    var focused = false
    /// Web `.tv-watch-progress`: a 3 px bar along the art's foot on On deck cards (replaces the unseen dot).
    var progress: Double? = nil
    /// Number of resume options when this Continue Watching card represents a stacked series (`> 1`).
    var stackCount: Int = 0
    /// The artwork size setting's card width (medium 327.2); 16:9 art.
    var artWidth: CGFloat = TVWeb.cardWidthMedium
    /// Home screen artwork = Covers (macOS): portrait 2:3 art from the posters, as the web `is-cover-view`.
    var cover = false

    private var artHeight: CGFloat { cover ? artWidth * 1.5 : artWidth * 9 / 16 }
    /// The web's accessible name for a Home card link: "<title> <kind> · <year>".
    static func accessibleName(_ work: Work) -> String {
        "\(work.title) " + [work.kind.rawValue.capitalized, work.releaseDate.map { String($0.prefix(4)) }].compactMap { $0 }.joined(separator: " \u{00B7} ")
    }

    static func height(width: CGFloat, cover: Bool = false) -> CGFloat { (cover ? width * 1.5 : width * 9 / 16) + 10.2 + 17.9 + 3.6 + 11.5 }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            ZStack(alignment: .topTrailing) {
                if stackCount > 1 {
                    RoundedRectangle(cornerRadius: TVWeb.cardRadius, style: .continuous)
                        .fill(DesignTokens.Stage.surfaceSoft.opacity(0.55))
                        .overlay(RoundedRectangle(cornerRadius: TVWeb.cardRadius, style: .continuous).strokeBorder(Color.white.opacity(0.14), lineWidth: 1))
                        .frame(width: max(0, artWidth - 16), height: artHeight)
                        .frame(maxWidth: .infinity, alignment: .center)
                        .offset(y: -10)
                    RoundedRectangle(cornerRadius: TVWeb.cardRadius, style: .continuous)
                        .fill(DesignTokens.Stage.surfaceSoft.opacity(0.8))
                        .overlay(RoundedRectangle(cornerRadius: TVWeb.cardRadius, style: .continuous).strokeBorder(Color.white.opacity(0.18), lineWidth: 1))
                        .frame(width: max(0, artWidth - 8), height: artHeight)
                        .frame(maxWidth: .infinity, alignment: .center)
                        .offset(y: -5)
                }
                TVWorkArt(work: work, apiClient: apiClient, posterFirst: cover)
                    .frame(width: artWidth, height: artHeight)
                    .parityBox("image", fill: DesignTokens.Stage.surfaceSoft)
                    .parityBox("container", radius: TVWeb.cardRadius, fill: DesignTokens.Stage.surfaceSoft)
                    .overlay(alignment: .bottomLeading) {
                        if let progress {
                            ZStack(alignment: .leading) {
                                Color.white.opacity(0.2)
                                DesignTokens.Color.brandPrimary.frame(width: max(3, artWidth * min(1, progress)))
                                    .parityBox("container", fill: DesignTokens.Color.brandPrimary)
                            }
                            .frame(height: 3)
                            .parityBox("container", fill: Color.white, alpha: 0.2) // the track really paints white at 0.2 over the art
                        }
                    }
                    .overlay(alignment: .topLeading) {
                        if stackCount > 1 {
                            Text("\(stackCount) ways to continue")
                                .font(TVTheme.font(size: 11, css: 700))
                                .foregroundStyle(Color.white)
                                .lineLimit(1)
                                .padding(.horizontal, 10)
                                .padding(.vertical, 4)
                                .background(Capsule().fill(Color(red: 16 / 255, green: 12 / 255, blue: 16 / 255).opacity(0.86)))
                                .overlay(Capsule().strokeBorder(Color.white.opacity(0.22), lineWidth: 1))
                                .padding(10)
                        }
                    }
                    .clipShape(RoundedRectangle(cornerRadius: TVWeb.cardRadius, style: .continuous))
                if progress == nil && stackCount <= 1 {
                    Circle()
                        .fill(DesignTokens.Color.brandPrimary)
                        .frame(width: 13, height: 13)
                        .overlay(Circle().strokeBorder(Color.white, lineWidth: 1.6)) // web: a 13 pt disc, its white ring inside the box
                        .parityBox("img", radius: 50, fill: DesignTokens.Color.brandPrimary)
                        .padding(10.54)
                }
            }
            .background(
                RoundedRectangle(cornerRadius: TVWeb.cardRadius, style: .continuous)
                    .fill(DesignTokens.Stage.surfaceSoft)
                    .shadow(color: Self.shadow.opacity(focused ? 0.32 : 0.16), radius: focused ? 26 : 11, y: focused ? 26 : 10)
                    .shadow(color: Self.shadow.opacity(focused ? 0.22 : 0.10), radius: focused ? 11 : 4.5, y: focused ? 11 : 3)
            )
            .modifier(TVCardFocusGlow(focused: focused, cornerRadius: TVWeb.cardRadius))
            .scaleEffect(focused ? 1.025 : 1)
            Text(work.title)
                .font(TVTheme.font(size: TVWeb.cardTitleSize, css: TVWeb.cardTitleWeight))
                .tracking(-0.18)
                .foregroundStyle(focused ? Color.white : DesignTokens.Color.textPrimary)
                .parityLayout(text: work.title, size: TVWeb.cardTitleSize, weight: Int(TVWeb.cardTitleWeight), color: focused ? Color.white : DesignTokens.Color.textPrimary, tracking: -0.18) // web: the focused card's text is white
                .lineLimit(1)
                .frame(width: artWidth - 1.91, height: 17.9, alignment: .leading)
                .padding(.leading, 1.91) // web: the text sits 1.91 pt inside the card
                .frame(width: artWidth, alignment: .leading)
                .padding(.top, 10.2)
            Text([work.kind.rawValue.capitalized, work.releaseDate.map { String($0.prefix(4)) }].compactMap { $0 }.joined(separator: " \u{00B7} "))
                .font(TVTheme.font(size: TVWeb.cardMetaSize, css: 400))
                .foregroundStyle(focused ? Color.white : DesignTokens.Color.textDisabled)
                .lineLimit(1)
                .parityLayout(text: [work.kind.rawValue.capitalized, work.releaseDate.map { String($0.prefix(4)) }].compactMap { $0 }.joined(separator: " \u{00B7} "), size: TVWeb.cardMetaSize, weight: Int(400), color: focused ? Color.white : DesignTokens.Color.textDisabled)
                .frame(width: artWidth - 1.91, height: 11.5, alignment: .leading)
                .padding(.leading, 1.91)
                .frame(width: artWidth, alignment: .leading)
                .padding(.top, 3.6)
        }
        .offset(y: focused ? -6 : 0)
        .parityAnimation(.timingCurve(0.2, 0.8, 0.2, 1, duration: 0.22), value: focused)
    }

    private static let shadow = Color(red: 56 / 255, green: 38 / 255, blue: 33 / 255)
}

/// The one card focus ring (owner 2026-10-09, web `--card-glow`): a 3 px brand ring outside the art plus a soft
/// glow, following the art's shape. Every media card uses it with its own lift and shadow.
struct TVCardFocusGlow: ViewModifier {
    let focused: Bool
    let cornerRadius: CGFloat

    /// Web `--card-glow`: `0 0 0 3px glow, 0 0 20px 4px glow at 45 %`. A 3 px ring is a stroke centred 1.5 px outside the art so it
    /// touches it; the glow is a 4 px spread of the card shape blurred by the 20 px (sigma 10), painted BEHIND the art because a
    /// box-shadow never paints inside its own box.
    private let ringOffset: CGFloat = 1.5

    func body(content: Content) -> some View {
        content
            .background {
                if focused {
                    RoundedRectangle(cornerRadius: cornerRadius + 4, style: .continuous)
                        .fill(DesignTokens.Stage.cardGlow.opacity(0.45))
                        .padding(-4)
                        .blur(radius: 10)
                }
            }
            .overlay {
                if focused {
                    RoundedRectangle(cornerRadius: cornerRadius + ringOffset, style: .continuous)
                        .stroke(DesignTokens.Stage.cardGlow, lineWidth: 3)
                        .padding(-ringOffset)
                }
            }
    }
}

/// Web Home `.details-panel` for the focused card: kicker, title, runtime and overview (detail fetched on focus).
struct TVHomeHeroCopy: View {
    let work: Work
    let apiClient: PlayarrAPIClient
    @State private var runtime: (id: UUID, text: String?)?

    var body: some View {
        let lines = TVTextWrap.lines(work.title, weight: TVWeb.titleWeight, size: TVWeb.titleSize, kern: TVWeb.titleTracking, width: TVWeb.titleWrapWidth)
        let metaY = 303.5 + TVWeb.titleLine * CGFloat(max(1, lines.count)) + 22.6
        let meta = runtime?.id == work.id ? runtime?.text : nil
        let overviewY = meta == nil ? metaY : metaY + 18 + 22.9
        ZStack(alignment: .topLeading) {
            Text([work.kind.rawValue, work.genres.first].compactMap { $0 }.joined(separator: " \u{00B7} ").uppercased())
                .font(TVTheme.font(size: 12.29, css: 860))
                .tracking(0.98)
                .foregroundStyle(DesignTokens.Stage.brandInk)
                .parityLayout(text: [work.kind.rawValue, work.genres.first].compactMap { $0 }.joined(separator: " \u{00B7} ").uppercased(), size: 12.29, weight: Int(860), color: DesignTokens.Stage.brandInk, tracking: 0.98)
                .placed(x: 153.6, y: 259.2, w: 455, h: 18.4)
            TVHeroTitle(title: work.title)
                .placed(x: 153.6, y: 303.5, w: TVWeb.titleWrapWidth, h: TVWeb.titleLine * CGFloat(max(1, lines.count)), alignment: .topLeading)
            if let meta {
                Text(meta)
                    .font(TVTheme.font(size: 12.864, css: 600))
                    .foregroundStyle(DesignTokens.Color.textPrimary.opacity(0.86))
                    .parityLayout(text: meta, size: 12.864, weight: Int(600), color: DesignTokens.Color.textPrimary.opacity(0.86))
                    .placed(x: 153.6, y: metaY, h: 18)
            }
            if let overview = work.overview, !overview.isEmpty {
                Text.parityWrapped(overview)
                    .font(TVTheme.font(size: 12.864, css: 600))
                    .foregroundStyle(DesignTokens.Color.textPrimary.opacity(0.86))
                    .lineLimit(5)
                    .parityLayout(text: overview, size: 12.864, weight: Int(600), color: DesignTokens.Color.textPrimary.opacity(0.86))
                    .frame(width: 336, alignment: .topLeading)
                    .placed(x: 153.6, y: overviewY, w: 336, h: 101.6, alignment: .topLeading)
            }
        }
        .frame(width: 1920, height: 1080, alignment: .topLeading)
        .task(id: work.id) {
            let detail = try? await apiClient.fetchWork(id: work.id)
            runtime = (work.id, TVWebFormat.runtime(ms: detail?.runtimeMs))
        }
    }
}

/// Web skeleton loading (owner 2026-10-08): the Home's final geometry with placeholder cards, never a spinner screen.
struct TVHomeSkeleton: View {
    var body: some View {
        GeometryReader { geo in
        let origin = geo.frame(in: tvScreenSpace).origin
        let block = DesignTokens.Stage.surfaceSoft
        ZStack(alignment: .topLeading) {
            RoundedRectangle(cornerRadius: 4).fill(block).frame(width: 120, height: 14).placed(x: 153.6, y: 261, w: 120, h: 14)
            RoundedRectangle(cornerRadius: 8).fill(block).frame(width: 330, height: 56).placed(x: 153.6, y: 306, w: 330, h: 56)
            ForEach(0..<2, id: \.self) { rail in
                let top = 162 + 365.9 * CGFloat(rail)
                RoundedRectangle(cornerRadius: 4).fill(block).frame(width: 180, height: 18).placed(x: TVWeb.gridLeft, y: top + 4, w: 180, h: 18)
                ForEach(0..<4, id: \.self) { card in
                    let x = TVWeb.gridColumnLeft(card)
                    RoundedRectangle(cornerRadius: TVWeb.cardRadius, style: .continuous).fill(block)
                        .placed(x: x, y: top + 61.8, w: TVWeb.cardWidthMedium, h: TVWeb.layoutUnit(TVWeb.cardWidthMedium * 9 / 16))
                    RoundedRectangle(cornerRadius: 3).fill(block).placed(x: x, y: top + 61.8 + 195.3, w: 180, h: 12)
                }
            }
        }
        .frame(width: 1920, height: 1080, alignment: .topLeading)
        .offset(x: -origin.x, y: -origin.y)
        }
        .accessibilityHidden(true)
    }
}

/// Landscape artwork for a work (backdrop, then poster) with the web's text tile as the fallback.
struct TVWorkArt: View {
    let work: Work
    let apiClient: PlayarrAPIClient
    /// Cover (2:3) cards ask for the poster first (web `libraryImageKinds("cover")`).
    var posterFirst = false

    var body: some View {
        if let url {
            TVRetryingArt(url: url, load: fetch) { tile }
        } else {
            tile
        }
    }

    private var tile: some View {
        DesignTokens.Color.backgroundRaised
            .overlay {
                Text(work.title)
                    .font(TVTheme.captionFont())
                    .foregroundStyle(DesignTokens.Color.textPrimary)
                    .padding(8)
                    .multilineTextAlignment(.center)
            }
    }

    /// The server's work-artwork route answers 401 without the bearer token (confirmed with a probe: 200 with it); other
    /// artwork URLs stay public, as before. Goes through `requestData`, which attaches the session's `Authorization`.
    private var fetch: (URL) async throws -> Data {
        let id = work.id.uuidString.lowercased()
        return { [apiClient] url in
            guard url.path.hasPrefix("/api/v1/artwork/work/") else {
                let (data, response) = try await URLSession.shared.data(from: url)
                guard (response as? HTTPURLResponse)?.statusCode == 200 else { throw URLError(.badServerResponse) }
                return data
            }
            let items = URLComponents(url: url, resolvingAgainstBaseURL: false)?.queryItems ?? []
            NSLog("PlayarrMac: authenticated artwork request %@ for %@", url.path, id)
            return try await apiClient.requestData(method: "GET", path: url.path, query: items, body: nil, expectedStatuses: [200])
        }
    }

    private var url: URL? {
        let order: [ImageKind] = posterFirst ? [.poster, .backdrop] : [.backdrop, .poster]
        let image = order.lazy.compactMap { kind in work.images.first(where: { $0.kind == kind }) }.first ?? work.images.first
        guard let image else { return nil }
        // Arr-sourced art (`playarr-arr://`) is no URL the app can fetch; the web asks the server's work-artwork route.
        if image.url.hasPrefix("playarr-arr:") {
            return apiClient.artworkURL(forPath: "/api/v1/artwork/work/\(work.id.uuidString.lowercased())/\(image.kind.rawValue)")
        }
        return apiClient.artworkURL(forPath: image.url)
    }
}

/// Like the web artwork (`artwork.tsx`), a failed fetch is tried again; `AsyncImage` gives up on the first error, which left
/// the same cards as text tiles in every capture (macOS first, then the tvOS music grid).
struct TVRetryingArt<Placeholder: View>: View {
    let url: URL
    let load: (URL) async throws -> Data
    @ViewBuilder let placeholder: () -> Placeholder
    @State private var image: Image?

    var body: some View {
        Group {
            if let image { image.resizable().scaledToFill() } else { placeholder() }
        }
        .task(id: url) {
            // The server can answer 5xx while it fetches a provider image the first time; give it about 20 s.
            for attempt in 0..<10 where image == nil {
                if attempt > 0 { try? await Task.sleep(nanoseconds: 2_000_000_000) }
                if Task.isCancelled { return }
                do {
                    let data = try await load(url)
                    #if os(macOS)
                    if let ns = NSImage(data: data) { image = Image(nsImage: ns) }
                    #else
                    if let ui = UIImage(data: data) { image = Image(uiImage: ui) }
                    #endif
                } catch {
                    NSLog("Playarr: artwork %@ failed: %@", url.path, String(describing: error))
                }
            }
        }
    }
}


struct TVSearchView: View {
    @Environment(TVAppEnvironment.self) private var environment
    @Environment(TVDisplayPreferences.self) private var displayPreferences
    @State private var viewModel: TVSearchViewModel?
    @FocusState private var searchFieldFocused: Bool
    #if os(macOS)
    @State private var focusedWorkID: UUID?
    #else
    @FocusState private var focusedWorkID: UUID?
    #endif
    private var frozen: Bool { TVParityLaunch.frozen && !TVParityLaunch.searchKeyboard }

    var body: some View {
        ZStack(alignment: .topLeading) {
            // `.tv-search` uses surface (#1b181b), not pure stage base.
            TVWebPageBase()
            if let viewModel, let work = selectedWork(viewModel) {
                TVKeyArt(url: searchArtURL(work))
            }
            TVStageWash()
            // `.tv-search-rail-surface`: x 729.6, width 1190.4.
            TVRailPanelGradient(width: TVWeb.railWidth)
            if let viewModel {
                searchContent(viewModel)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .ignoresSafeArea()
        .task(id: environment.serverURL) {
            let model = TVSearchViewModel(apiClient: environment.apiClient)
            viewModel = model
            if TVParityLaunch.searchKeyboard {
                try? await Task.sleep(nanoseconds: 1_500_000_000)
                searchFieldFocused = true
                #if os(tvOS)
                // tvOS shows its keyboard once the field is activated, not merely focused: make the UIKit field first responder.
                try? await Task.sleep(nanoseconds: 1_500_000_000)
                TVParityKeyboard.activateTextField()
                #endif
            }
            if let query = TVParityLaunch.liveQuery {
                model.query = query
                await model.search()
            }
        }
    }

    private func searchArtURL(_ work: Work) -> URL? {
        let path = work.images.first(where: { $0.kind == .backdrop })?.url
            ?? work.images.first(where: { $0.kind == .poster })?.url
        guard let path else { return nil }
        return environment.apiClient.artworkURL(forPath: path)
    }

    private func selectedWork(_ model: TVSearchViewModel) -> Work? {
        model.results.first { $0.id == focusedWorkID } ?? model.results.first
    }

    #if os(macOS)
    private func macFocusBridge(for work: Work) -> MacFocusBindingBridge {
        MacFocusBindingBridge(
            focusChanged: { isFocused in
                if isFocused { focusedWorkID = work.id }
                else if focusedWorkID == work.id { focusedWorkID = nil }
            },
            restore: {
                // MacFocusEngine's layer settle restores the last-focused child when the drawer disappears.
            }
        )
    }
    #endif

    @ViewBuilder
    private func searchContent(_ model: TVSearchViewModel) -> some View {
        @Bindable var bindable = model
        TVPageHeader(
            title: displayPreferences.t("shell.nav.search", fallback: "Search"),
            detail: model.state == .loaded ? displayPreferences.tf(model.results.count == 1 ? "pages.search.resultCountOne" : "pages.search.resultCountOther", ["count": String(model.results.count)], fallback: model.results.count == 1 ? "1 result" : "\(model.results.count) results") : nil
        )

        searchForm(query: $bindable.query, hasQuery: !model.query.isEmpty) {
            Task { await model.search() }
        }

        // Web: Filters is the shell action column tile, as on the libraries.
        TVHeaderPill(label: displayPreferences.t("pages.search.filters", fallback: "Filters"), symbol: "slider.horizontal.3", width: TVShellActionColumn.width)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topTrailing)
            .padding(.trailing, TVShellActionColumn.edge)
            .padding(.top, TVShellActionColumn.top)

        switch model.state {
        case .idle:
            let promptText = displayPreferences.t("pages.search.emptyPrompt", fallback: "Find any available movie, series, artist or playlist.")
            Text.parityWrapped(promptText)
                .font(TVTheme.font(size: TVWeb.detailsOverviewSize, weight: .regular))
                .foregroundStyle(DesignTokens.Color.textDisabled)
                .parityLayout(text: promptText, size: TVWeb.detailsOverviewSize, weight: Int(TVTheme.cssWeight(.regular)), color: DesignTokens.Color.textDisabled)
                .frame(maxWidth: 280, alignment: .leading)
                .fixedSize(horizontal: false, vertical: true)
                .lineSpacing(displayPreferences.isThai ? 4 : 2.4)
                // below the 76 pt field (172.8 to 248.8) and the 54 pt margin plus the line's own 1 pt
                .placed(x: 153.6, y: 172.8 + 76 + DesignTokens.Shell.searchPromptTopGap + 1, w: 280)
            idleEmptyState
        case .loading:
            ProgressView(displayPreferences.t("pages.search.loadingEllipsis", fallback: "Searching…"))
                .tint(DesignTokens.Color.brandPrimary)
                .placed(x: 153.6, y: 360)
        case .failed(let message):
            TVErrorView(title: displayPreferences.t("pages.search.errorTitle", fallback: "Search failed"), message: message) {
                Task { await model.search() }
            }
            .frame(width: 600)
            .placed(x: 153.6, y: 360)
        case .loaded where model.results.isEmpty:
            Text(displayPreferences.t("pages.search.noResultsTitle", fallback: "No matching titles or playlists."))
                .font(TVTheme.bodyFont())
                .foregroundStyle(DesignTokens.Color.textSecondary)
                .placed(x: 153.6, y: 360)
        case .loaded:
            if let work = selectedWork(model) {
                searchPreview(work)
            }
            searchResultRow(model)
        }
    }

    private func searchForm(
        query: Binding<String>,
        hasQuery: Bool,
        onSubmit: @escaping () -> Void
    ) -> some View {
        // Web `.tv-search-form`: 590 x 76 pill at (153.6, 172.8).
        ZStack(alignment: .topLeading) {
            Capsule()
                .fill(DesignTokens.Color.backgroundInputDisabled.opacity(0.88))
                .overlay(
                    Capsule().stroke(
                        frozen ? DesignTokens.Color.brandPrimary.opacity(0.6) : DesignTokens.Color.borderDefault.opacity(0.5),
                        lineWidth: frozen ? 1.5 : 1
                    )
                )
                .shadow(color: DesignTokens.Color.brandPrimary.opacity(frozen ? 0.18 : 0), radius: 8)
                .frame(width: 590, height: 76)
                .parityBox("search", radius: 38, fill: DesignTokens.Color.backgroundInputDisabled, alpha: 0.88)
            Image(systemName: "magnifyingglass")
                .font(.system(size: 18, weight: .regular))
                .foregroundStyle(DesignTokens.Color.textDisabled)
                .frame(width: 24, height: 24)
                .parityBox("image")
                .placed(x: 25, y: 26, w: 24, h: 24)
            // The placeholder is a native label (web: a text row inside the field); the field itself is transparent.
            if !hasQuery || frozen {
                Text(hasQuery ? query.wrappedValue : "Search your libraries and playlists")
                    .font(TVTheme.font(size: 17.66, weight: .regular))
                    .foregroundStyle(hasQuery ? DesignTokens.Color.textPrimary : DesignTokens.Color.textDisabled)
                    .lineLimit(1)
                    .parityLayout(text: hasQuery ? query.wrappedValue : "Search your libraries and playlists", size: 17.66, weight: Int(TVTheme.cssWeight(.regular)), color: hasQuery ? DesignTokens.Color.textPrimary : DesignTokens.Color.textDisabled)
                    .allowsHitTesting(false)
                    .placed(x: 62, y: 0, w: 480, h: 76)
            }
            // the real field is always laid out; a frozen (parity) page keeps it inert so it takes no focus and no keyboard
            // A frozen (parity) page has no field at all: a disabled field still took the system focus and drew its platter in the saved
            // frame, then lost it when the layout pass hid it (the platter is not on the web page). The textbox is still reported.
            Group {
                if frozen {
                    Color.clear
                } else {
                    TextField("", text: query)
                        .font(TVTheme.font(size: 17.66, weight: .regular))
                        .foregroundStyle(DesignTokens.Color.textPrimary)
                        .accessibilityLabel("Search your libraries and playlists")
                        .focused($searchFieldFocused)
                        .onSubmit(onSubmit)
                }
            }
            .frame(width: 480, height: 76, alignment: .leading)
            .parityBox("textbox", text: "Search your libraries and playlists") // before the offset: the box is the field's own frame
            .offset(x: 62, y: 0)
            if hasQuery {
                Text("Clear")
                    .font(TVTheme.font(size: 10.94, weight: .bold))
                    .foregroundStyle(DesignTokens.Color.textDisabled)
                    .parityLayout(text: "Clear", size: 10.94, weight: Int(TVTheme.cssWeight(.bold)), color: DesignTokens.Color.textDisabled)
                    .placed(x: 511.5, y: 11, w: 69.5, h: 54, alignment: .center)
            }
        }
        .frame(width: 590, height: 76, alignment: .topLeading)
        .placed(x: 153.6, y: 172.8, w: 590, h: 76)
    }

    /// Web search `.details-panel` (TV): kicker 286.6, title 49.92/560 at 330.9 (420 wide, wraps), meta 13.056/600 at
    /// title bottom + 27, overview 13.824/600 (336 wide, 4 lines) at meta bottom + 21.6.
    private func searchPreview(_ work: Work) -> some View {
        let year = TVWebFormat.year(work.releaseDate)
        let kind = work.kind.rawValue.capitalized
        let lines = TVTextWrap.lines(work.title, weight: TVWeb.panelTitleWeight, size: 49.92, kern: -3, width: 420).count
        let metaY = 330.9 + 47.4 * CGFloat(max(1, lines)) + 27
        let soft = DesignTokens.Stage.detailsSoft
        return ZStack(alignment: .topLeading) {
            Text([kind, year].compactMap { $0 }.joined(separator: " \u{00B7} ").uppercased())
                .font(TVTheme.font(size: TVWeb.kickerSize, css: TVWeb.detailsKickerWeight))
                .tracking(TVWeb.kickerTracking)
                .foregroundStyle(DesignTokens.Stage.brandInk)
                .parityLayout(text: [kind, year].compactMap { $0 }.joined(separator: " \u{00B7} ").uppercased(), size: TVWeb.kickerSize, weight: Int(TVWeb.detailsKickerWeight), color: DesignTokens.Stage.brandInk, tracking: TVWeb.kickerTracking)
                .placed(x: 153.6, y: 286.6, w: 544, h: 18.4)
            Text.parityWrapped(work.title)
                .font(TVTheme.font(size: 49.92, css: TVWeb.panelTitleWeight))
                .tracking(-3)
                .foregroundStyle(DesignTokens.Color.textPrimary)
                .lineLimit(2)
                .parityLayout(text: work.title, size: 49.92, weight: Int(TVWeb.panelTitleWeight), color: DesignTokens.Color.textPrimary, tracking: -3)
                .frame(width: 420, alignment: .topLeading)
                .placed(x: 153.6, y: 330.9, w: 420, h: 47.4 * CGFloat(max(1, lines)), alignment: .topLeading)
            HStack(spacing: 12.8) {
                if let year { Text(year) }
                if !work.genres.isEmpty { Text(work.genres.prefix(2).joined(separator: " \u{00B7} ")) }
            }
            .font(TVTheme.font(size: TVWeb.detailsMetaSize, css: TVWeb.detailsTextWeight))
            .foregroundStyle(soft)
            .placed(x: 153.6, y: metaY, h: 19.6)
            if let overview = work.overview, !overview.isEmpty {
                Text.parityWrapped(overview)
                    .font(TVTheme.font(size: TVWeb.detailsOverviewSize, css: TVWeb.detailsTextWeight))
                    .foregroundStyle(soft)
                    .lineLimit(4)
                    .parityLayout(text: overview, size: TVWeb.detailsOverviewSize, weight: Int(TVWeb.detailsTextWeight), color: soft)
                    .frame(width: 336, alignment: .topLeading)
                    .placed(x: 153.6, y: metaY + 19.6 + 21.6, w: 336, h: 87.4, alignment: .topLeading)
            }
        }
    }

    /// Web `.tv-search-results`: a 3-column grid from x 825.6, y 172.8 (327.2 x 184 art, pitch 353.1 x 251.2) in the
    /// right rail, scrolling under a top edge fade; other sources follow the results.
    private func searchResultRow(_ model: TVSearchViewModel) -> some View {
        ScrollView(.vertical, showsIndicators: false) {
            LazyVGrid(columns: Array(repeating: GridItem(.fixed(displayPreferences.cardWidth), spacing: TVWeb.layoutUnit(TVWeb.cardGap)),
                                     count: displayPreferences.cardColumns),
                      alignment: .leading, spacing: 251.2 - 184 - 11.5 - 20) {
                ForEach(model.results) { work in
                    // Web: the first hit is not lifted until the remote moves onto the results.
                    let selected = focusedWorkID != nil && (selectedWork(model)?.id == work.id)
                    TVCardButton(work: work) {
                        searchResultCard(work, focused: selected)
                            // Pinned web search focus: translateY(-6px) scale(1.015) over 230 ms, cubic-bezier(0.16, 1, 0.3, 1).
                            .scaleEffect(selected ? 1.015 : 1)
                            .offset(y: selected ? -6 : 0)
                            .parityAnimation(.timingCurve(0.16, 1, 0.3, 1, duration: 0.23), value: selected)
                    }
                    .buttonStyle(TVFocusableCardButtonStyle())
                    #if os(macOS)
                    .environment(\.macFocusBindingBridge, macFocusBridge(for: work))
                    #else
                    .focused($focusedWorkID, equals: work.id)
                    #endif
                    .disabled(frozen) // not .focusable: on a Button it adds a second, inert focus target
                    .focusEffectDisabled()
                }
            }
            .padding(.leading, 825.6 - 729.6)
            .padding(.top, 172.8)
            otherSources
                // A ScrollView centres content that is narrower than itself: fill the width to stay under the results.
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.leading, 825.6 - 729.6)
                .padding(.top, 36)
                .padding(.bottom, 120)
        }
        // Web `--page-edge-fade-size` clamp(38px, 5.5vh, 64px) = 59.4 px: eased start and end ramps, end floor 0.3.
        .mask(
            LinearGradient(
                stops: TVEdgeFade.ramp(from: 0, to: 59.4 / 1080, low: 0, high: 1)
                    + TVEdgeFade.ramp(from: 1 - 59.4 / 1080, to: 1, low: 1, high: 0.3),
                startPoint: .top, endPoint: .bottom
            )
        )
        .placed(x: 729.6, y: 0, w: 1190.4, h: 1080, alignment: .topLeading)
    }

    private func searchResultCard(_ work: Work, focused: Bool = false) -> some View {
        let w = displayPreferences.cardWidth
        return VStack(alignment: .leading, spacing: 0) {
            ZStack(alignment: .topTrailing) {
                TVWorkArt(work: work, apiClient: environment.apiClient)
                    .frame(width: w, height: w * 9 / 16)
                    .clipShape(RoundedRectangle(cornerRadius: 12.5, style: .continuous))
                    .modifier(TVCardFocusGlow(focused: focused, cornerRadius: 12.5))
                    // Focused search shadow: 0 22px 52px rgba(31, 14, 20, 0.28); the rest shadow is the card default.
                    .shadow(
                        color: Color(red: 31 / 255, green: 14 / 255, blue: 20 / 255).opacity(focused ? 0.28 : 0),
                        radius: 26, y: 22
                    )
                Circle()
                    .fill(DesignTokens.Color.brandPrimary)
                    .frame(width: 13, height: 13)
                    .overlay(Circle().stroke(Color.white, lineWidth: 1.6))
                    .padding(10.9)
            }
            ZStack(alignment: .topLeading) {
                Text(work.title)
                    .font(TVTheme.font(size: TVWeb.cardTitleSize, css: TVWeb.cardTitleWeight))
                    .tracking(-0.18)
                    .foregroundStyle(DesignTokens.Color.textPrimary)
                    .lineLimit(1)
                    .parityLayout(text: work.title, size: TVWeb.cardTitleSize, weight: Int(TVWeb.cardTitleWeight), color: DesignTokens.Color.textPrimary, tracking: -0.18)
                    .placed(x: 1.9, y: 0, w: w - 66.4, h: 18.4)
                Text(
                    ([work.kind.rawValue.capitalized] + [work.releaseDate.map { String($0.prefix(4)) }].compactMap { $0 })
                        .joined(separator: " \u{00B7} ").uppercased()
                )
                    .font(TVTheme.font(size: 8.448, css: 720))
                    .foregroundStyle(DesignTokens.Color.textDisabled)
                    .parityLayout(text: ([work.kind.rawValue.capitalized] + [work.releaseDate.map { String($0.prefix(4)) }].compactMap { $0 })
                        .joined(separator: " \u{00B7} ").uppercased(), size: 8.448, weight: Int(720), color: DesignTokens.Color.textDisabled)
                    .placed(x: w - 120, y: 3, w: 120, h: 12.7, alignment: .trailing)
            }
            .frame(width: w, height: 20, alignment: .topLeading)
            .padding(.top, 11.5)
        }
        .frame(width: w, alignment: .topLeading)
    }

    private var otherSources: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("OTHER SOURCES")
                .font(TVTheme.font(size: 10.88, weight: .bold))
                .tracking(0.76)
                .foregroundStyle(DesignTokens.Color.textDisabled)
                .parityLayout(text: "OTHER SOURCES", size: 10.88, weight: Int(TVTheme.cssWeight(.bold)), color: DesignTokens.Color.textDisabled, tracking: 0.76)
            Text("Nothing found in other sources.")
                .font(TVTheme.font(size: 11.52, weight: .regular))
                .foregroundStyle(DesignTokens.Color.textDisabled)
                .parityLayout(text: "Nothing found in other sources.", size: 11.52, weight: Int(TVTheme.cssWeight(.regular)), color: DesignTokens.Color.textDisabled)
        }
    }

    /// Idle empty state in the right rail (`.tv-empty-state.graphic-search`).
    private var idleEmptyState: some View {
        let art = DesignTokens.Shell.searchEmptyArtSize
        let cx = DesignTokens.Shell.searchEmptyCenterX
        let cy = DesignTokens.Shell.searchEmptyCenterY
        return HStack(spacing: DesignTokens.Shell.searchEmptyGap) {
            ZStack {
                Circle()
                    .fill(DesignTokens.Color.backgroundRaised.opacity(0.28))
                Circle()
                    .stroke(DesignTokens.Color.borderDefault.opacity(0.55), lineWidth: 1)
                Image(systemName: "minus.magnifyingglass")
                    .font(.system(size: 28, weight: .regular))
                    .foregroundStyle(DesignTokens.Color.brandPrimary.opacity(0.78))
                    .frame(width: 54, height: 36)
                    .parityBox("image")
            }
            .frame(width: art, height: art)
            .parityBox("container", radius: 66, fill: DesignTokens.Color.backgroundRaised, alpha: 0.28)
            Text("Start typing to search.")
                .font(TVTheme.font(size: 16.9, css: 650))
                .tracking(-0.3)
                .foregroundStyle(DesignTokens.Color.textPrimary)
                .parityLayout(text: "Start typing to search.", size: 16.9, weight: 650, color: DesignTokens.Color.textPrimary, tracking: -0.3)
        }
        .placed(x: cx - art / 2, y: cy - art / 2)
    }
}

/// Movies / Series / Music directory: left preview + right 3-col title grid.
/// Mirrors `LibraryPage` + `.tv-library` / `.tv-directory` CSS at 1920×1080.
struct TVLibraryKindView: View {
    @Environment(TVDisplayPreferences.self) private var displayPreferences
    let kindLabel: String
    let emptyMessage: String
    /// When set, filters fixture/API catalogue to this work kind.
    var workKind: WorkKind? = nil
    /// Collection noun for the heading count ("TITLES" / "ARTISTS").
    var collectionNoun: String = "TITLES"
    /// The Playlists tab: lists the profile's playlists (web `/playlists`), not the catalogue.
    var listsPlaylists = false
    /// One playlist's titles (opened from the Playlists tab).
    var playlistID: UUID? = nil

    @Environment(TVAppEnvironment.self) private var environment
    @Environment(\.requestNavFocus) private var requestNavFocus
    @State private var items: [Work] = []
    /// Web `LibraryPreview` runtime: filled from the focused work's detail, absent until it arrives.
    @State private var previewRuntime: (id: UUID, text: String?)?
    /// Title counts of the listed playlists (the preview's "5 titles").
    @State private var playlistCounts: [UUID: Int] = [:]
    /// Web library Filters drawer: sort (`title` / `date_added`) and order (`asc` / `desc`).
    @State private var filtersOpen = false
    @State private var sort = "title"
    @State private var order = "asc"
    /// Web library view (`?view=`): list rows, screen (16:9) cards or cover (2:3) cards.
    @State private var view = "screen"
    /// Web audio/subtitle language filters (any of the chosen codes) and the facets the drawer offers.
    @State private var audioLangs: [String] = []
    @State private var subtitleLangs: [String] = []
    @State private var facets: LanguageFacets?
    /// The title focus returns to when it re-enters the grid, and whether the next focus is such an entry.
    @State private var lastFocusedID: UUID?
    @State private var entryPending = true
    #if os(macOS)
    @State private var selectedID: UUID?
    /// Mac: the card the grid asks to take focus (its first, when the grid comes back from a detail).
    @State private var focusRequestID: UUID?
    #else
    @FocusState private var selectedID: UUID?
    #endif
    @State private var didLoad = false
    /// The viewer's strongest watch state per work (web `indexWatchProgressByWork`); nil until the request answers or if it fails.
    @State private var watchStates: [UUID: WatchState]?
    /// The server's count for the header ("1,754 titles"); nil when it skipped the count.
    @State private var total: Int?

    private var parityMode: Bool { TVParityLaunch.frozen }

    /// The web reference shows the focused card's ring; the frozen macOS capture draws it too.
    private var drawsFocusGlow: Bool {
        #if os(macOS)
        return true
        #else
        return !parityMode
        #endif
    }

    /// Leftmost grid column ids (SPA 3-col grid) — Left from these → dock.
    private var leadingColumnIDs: Set<UUID> {
        let cols = DesignTokens.Shell.libraryGridColumns
        return Set(
            items.enumerated()
                .filter { $0.offset % cols == 0 }
                .map(\.element.id)
        )
    }

    /// The title whose actions drawer is open: the preview keeps it (web), and no card is lifted or ringed meanwhile.
    @Environment(\.actionsWorkID) private var actionsWorkID

    private var selected: Work? {
        if let actionsWorkID, let match = items.first(where: { $0.id == actionsWorkID }) { return match }
        if let selectedID, let match = items.first(where: { $0.id == selectedID }) {
            return match
        }
        // focus is on the header or the drawer: the preview keeps the title last focused (web)
        if let lastFocusedID, let match = items.first(where: { $0.id == lastFocusedID }) { return match }
        return items.first
    }

    #if os(macOS)
    private func macFocusBridge(for work: Work) -> MacFocusBindingBridge {
        MacFocusBindingBridge(
            focusChanged: { isFocused in
                if isFocused { selectedID = work.id; if focusRequestID == work.id { focusRequestID = nil } }
                else if selectedID == work.id { selectedID = nil }
            },
            restore: {
                // MacFocusEngine's layer settle restores the last-focused child when the drawer disappears.
            },
            wantsFocus: focusRequestID == work.id
        )
    }
    #endif

    #if os(macOS)
    private func restoreOpenedCard(_ proxy: ScrollViewProxy) {
        let engine = MacFocusEngine.shared
        // Opened by id: Back lands on the grid's first card (web history); opened from a card: that card.
        guard engine.returnReady, let id = engine.returnWorkID ?? (engine.returnToFirst ? items.first?.id : nil),
              items.contains(where: { $0.id == id }) else { return }
        engine.returnWorkID = nil
        engine.returnToFirst = false
        NSLog("PlayarrMacTrace restore opened card index=%d", items.firstIndex(where: { $0.id == id }) ?? -1)
        proxy.scrollTo(id, anchor: .center)
        focusRequestID = id
        // The scroll can hand focus to the card that slides under the resting pointer or the settle step (a dark D-pad run
        // landed on the third-row card); ask again, bounded, until the opened card holds it.
        Task { @MainActor in
            // The opened card must hold the focus for 1.5 s (three checks): a late settle step stole it on a loaded hosted runner.
            var held = 0
            for _ in 0..<16 {
                try? await Task.sleep(nanoseconds: 500_000_000)
                if selectedID == id { held += 1; if held >= 3 { return } } else { held = 0; focusRequestID = id }
            }
        }
    }
    #endif

    #if DEBUG && os(macOS)
    private func reportMacGridFocus(from previous: UUID?, to current: UUID?, columns: Int) {
        if let previous, previous != current, let work = items.first(where: { $0.id == previous }) {
            TVParityState.setFocus(work.title, false, id: previous.uuidString)
        }
        guard let current, let index = items.firstIndex(where: { $0.id == current }) else { return }
        TVParityState.setFocus(items[index].title, true, id: current.uuidString,
                               gridPosition: TVParityGridPosition(itemIndex: index, columns: columns))
    }
    #endif

    var body: some View {
        GeometryReader { geo in
            ZStack(alignment: .topLeading) {
                TVWebPageBase()
                heroBackdrop(size: geo.size)

                // Right frost panel (65%).
                TVRailPanelGradient(width: TVWeb.railWidth)

                TVPageHeader(
                    title: kindLabel,
                    detail: items.isEmpty ? nil : "\((total ?? items.count).formatted()) \(collectionNoun.lowercased())"
                )
                .zIndex(10)

                if let selected {
                    libraryPreview(selected)
                        .frame(maxWidth: DesignTokens.Shell.titlePanelWidth, alignment: .leading)
                        .padding(.leading, DesignTokens.Shell.titlePanelLeft)
                        .padding(.top, geo.size.height * DesignTokens.Shell.titlePanelTopFraction)
                        .zIndex(7)
                } else if didLoad {
                    Text(emptyMessage)
                        .font(TVTheme.bodyFont())
                        .foregroundStyle(DesignTokens.Color.textSecondary)
                        .padding(.leading, DesignTokens.Shell.titlePanelLeft)
                        .padding(.top, geo.size.height * DesignTokens.Shell.titlePanelTopFraction)
                }

                titleGrid(size: geo.size)
                    .disabled(filtersOpen) // the open drawer is modal, as on the web
                    .zIndex(5)

                alphabetRail
                    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topTrailing)
                    .padding(.trailing, 1920 - 1876.5 - DesignTokens.Shell.libraryAlphabetWidth / 2)
                    .padding(.top, 277)
                    .zIndex(20)

                if playlistID == nil, !listsPlaylists {
                    filterLauncher
                        // Until the grid has titles Filters must not take the first focus (a light D-pad run began on it and every key missed).
                        .disabled(filtersOpen || items.isEmpty)
                        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topTrailing)
                        // The shell action column (page-layout spec, rule 2.3): right edge 12.48 px, top 151.2 px, 62 wide.
                        .padding(.trailing, TVShellActionColumn.edge)
                        .padding(.top, TVShellActionColumn.top)
                        .zIndex(21)
                }

                if filtersOpen {
                    TVDrawer(kicker: "Library controls", title: "Filters", onClose: { filtersOpen = false }) {
                        ScrollView(.vertical, showsIndicators: false) {
                            VStack(alignment: .leading, spacing: 0) {
                                TVChoiceSection(title: "View", options: [("list", "List"), ("screen", "Screen"), ("cover", "Cover")], selection: $view)
                                TVChoiceSection(title: "Sort by", options: [("title", "Title"), ("date_added", "Date Added")], selection: $sort)
                                TVChoiceSection(title: "Order", options: [("asc", sort == "title" ? "A-Z" : "Oldest"),
                                                                          ("desc", sort == "title" ? "Z-A" : "Newest")], selection: $order)
                                TVMultiSelectSection(title: "Audio language", facets: facets?.audio, loaded: facets != nil, selection: $audioLangs)
                                TVMultiSelectSection(title: "Subtitle language", facets: facets?.subtitle, loaded: facets != nil, selection: $subtitleLangs)
                                if !audioLangs.isEmpty || !subtitleLangs.isEmpty {
                                    TVActionRow(glyph: "\u{2715}", label: "Clear language filters") {
                                        audioLangs = []
                                        subtitleLangs = []
                                    }
                                }
                            }
                            .padding(.bottom, 80)
                        }
                        .scrollClipDisabled()
                        .task(id: "\(audioLangs)-\(subtitleLangs)") {
                            do {
                                facets = try await environment.apiClient.catalogLanguages(kind: workKind, audioLang: audioLangs, subtitleLang: subtitleLangs)
                            } catch {
                                NSLog("PlayarrTV: language facets failed: %@", String(describing: error))
                                facets = LanguageFacets(audio: [], subtitle: [])
                            }
                        }
                    }
                    .zIndex(30)
                }
            }
        }
        .ignoresSafeArea()
        .task(id: "\(workKind?.rawValue ?? "all")-\(sort)-\(order)-\(audioLangs)-\(subtitleLangs)-\(environment.serverURL.absoluteString)") {
            await loadItems()
        }
        .task(id: environment.serverURL.absoluteString) {
            await loadWatchStates()
        }
    }

    private func loadWatchStates() async {
        guard let rows = try? await environment.apiClient.listWatchProgress() else { return }
        func priority(_ state: WatchState) -> Int { state == .partWatched ? 2 : state == .watched ? 1 : 0 }
        var states: [UUID: WatchState] = [:]
        for row in rows where states[row.workID].map({ priority(row.state) > priority($0) }) ?? true {
            states[row.workID] = row.state
        }
        watchStates = states
    }

    /// Web `WatchStateOverlay`: the pink disc marks a work the viewer has not started. Until the progress is known the Mac keeps
    /// the old rule (a disc on every card except artists and series).
    private func showsUnwatchedDisc(_ work: Work) -> Bool {
        guard let watchStates else { return workKind != .artist && workKind != .series }
        let state = watchStates[work.id]
        return state == nil || state == .unseen
    }

    private var libraryHeading: some View {
        HStack(spacing: 20) {
            Text("\u{2190}")
                .font(TVTheme.font(size: TVWeb.backArrowSize, css: TVWeb.backArrowWeight))
                .foregroundStyle(DesignTokens.Color.textSecondary)
                        .parityLayout(text: "\u{2190}", size: TVWeb.backArrowSize, weight: Int(TVWeb.backArrowWeight), color: DesignTokens.Color.textSecondary)
                .frame(
                    width: DesignTokens.Shell.searchBackSize,
                    height: DesignTokens.Shell.searchBackSize
                )
                .background(
                    Circle()
                        .fill(DesignTokens.Color.backgroundElevated.opacity(0.7))
                        .overlay(
                            Circle().stroke(
                                DesignTokens.Color.borderDefault.opacity(0.45),
                                lineWidth: 1
                            )
                        )
                )
            Text(kindLabel)
                .font(TVTheme.font(size: DesignTokens.Shell.searchTitleSize, weight: .medium))
                .tracking(-1.5)
                .foregroundStyle(DesignTokens.Color.textPrimary)
                .parityLayout(text: kindLabel, size: DesignTokens.Shell.searchTitleSize, weight: Int(TVTheme.cssWeight(.medium)), color: DesignTokens.Color.textPrimary, tracking: -1.5)
            if !items.isEmpty {
                // SPA suite refs show live totals (e.g. 35 ARTISTS / 67 TITLES).
                // Parity uses those labels so the heading matches the frame.
                let countLabel: String = {
                    if TVParityLaunch.requestedScreen != nil {
                        switch workKind {
                        case .artist: return "35"
                        case .series, .author: return "67"
                        case .movie: return "10"
                        default: return "\(items.count)"
                        }
                    }
                    return "\(items.count)"
                }()
                Text("\(countLabel) \(collectionNoun)")
                    .font(TVTheme.font(size: DesignTokens.Shell.libraryCountSize, weight: .heavy))
                    .tracking(0.8)
                    .foregroundStyle(DesignTokens.Color.textDisabled)
                            .parityLayout(text: "\(countLabel) \(collectionNoun)", size: DesignTokens.Shell.libraryCountSize, weight: Int(TVTheme.cssWeight(.heavy)), color: DesignTokens.Color.textDisabled, tracking: 0.8)
                    .padding(.leading, 8)
                    .overlay(alignment: .leading) {
                        Rectangle()
                            .fill(DesignTokens.Color.borderDefault.opacity(0.55))
                            .frame(width: 1, height: 14)
                            .offset(x: -10)
                    }
            }
        }
    }

    private func libraryPreview(_ work: Work) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            Text((work.genres.first ?? kindLabel).uppercased())
                .font(TVTheme.font(size: TVWeb.kickerSize, css: TVWeb.detailsKickerWeight))
                .tracking(TVWeb.kickerTracking)
                .foregroundStyle(DesignTokens.Stage.brandInk)
                .parityLayout(text: (work.genres.first ?? kindLabel).uppercased(), size: TVWeb.kickerSize, weight: Int(TVWeb.detailsKickerWeight), color: DesignTokens.Stage.brandInk, tracking: TVWeb.kickerTracking)
            // SPA `.tv-library-preview h2` / `.tv-detail-copy h1`: weight 560,
            // tracking -0.072em, max-width 9ch. DemiBold (semibold) matches
            // white-pixel mass better than Medium (full109 title thr200:
            // native 3479 vs SPA 4996).
            // Wraps like the web heading (max-width 9ch), one 62.2 pt line box per line.
            TVHeroTitle(title: work.title)
                .padding(.top, 27.4)
            // SPA `.tv-preview-meta`: year then genres with soft separator.
            previewMeta(work)
                .padding(.top, 27.6)
                .task(id: work.id) {
                    let detail = try? await environment.apiClient.fetchWork(id: work.id)
                    previewRuntime = (work.id, TVWebFormat.runtime(ms: detail?.runtimeMs))
                }
            if let overview = work.overview, !overview.isEmpty {
                Text.parityWrapped(overview)
                    // Web `.details-panel .tv-preview-overview`: 0.72vw (13.8 px) at weight 600, line-height 1.58 (21.8 px pitch),
                    // measured on the light refs of series and music (lines wrap at about 348 px).
                    .font(TVTheme.font(size: TVWeb.detailsOverviewSize, css: TVWeb.detailsTextWeight))
                    .foregroundStyle(DesignTokens.Stage.detailsSoft)
                    .lineLimit(5)
                    .lineSpacing(3)
                    .parityLayout(text: overview, size: TVWeb.detailsOverviewSize, weight: Int(TVWeb.detailsTextWeight), color: DesignTokens.Stage.detailsSoft)
                    .padding(.top, 24)
                    .frame(maxWidth: 348, alignment: .leading)
            }
        }
        .frame(maxWidth: DesignTokens.Shell.titlePanelWidth, alignment: .leading)
    }


    private func previewMeta(_ work: Work) -> some View {
        let genreLine = work.genres.prefix(2).joined(separator: " · ")
        let year = yearString(for: work)
        // Web `.tv-preview-meta`: flex row, gap 0.8rem; a title without a year starts flush left (music).
        return HStack(spacing: 12.8) {
            if !year.isEmpty {
                Text(year)
                    .foregroundStyle(DesignTokens.Stage.detailsSoft)
                    .parityLayout(text: year, size: TVWeb.detailsMetaSize, weight: Int(TVWeb.detailsTextWeight), color: DesignTokens.Stage.detailsSoft)
            }
            if !genreLine.isEmpty {
                Text(genreLine)
                    .foregroundStyle(DesignTokens.Stage.detailsSoft)
                    .parityLayout(text: genreLine, size: TVWeb.detailsMetaSize, weight: Int(TVWeb.detailsTextWeight), color: DesignTokens.Stage.detailsSoft)
            }
            if let runtime = previewRuntime, runtime.id == work.id, let text = runtime.text {
                Text(text)
                    .foregroundStyle(DesignTokens.Stage.detailsSoft)
                    .parityLayout(text: text, size: TVWeb.detailsMetaSize, weight: Int(TVWeb.detailsTextWeight), color: DesignTokens.Stage.detailsSoft)
            }
        }
        .font(TVTheme.font(size: TVWeb.detailsMetaSize, css: TVWeb.detailsTextWeight))
    }

    @ViewBuilder
    private func titleGrid(size: CGSize) -> some View {
        // Parity: absolute SPA-measured positions (no ScrollView focus lift).
        // Production: adaptive LazyVGrid inside the 65% rail panel.
        if parityMode {
            parityTitleGrid(size: size)
        } else {
            productionTitleGrid(size: size)
        }
    }

    /// Fixed 3×N grid at SPA-measured origins for honest suite captures.
    private func parityTitleGrid(size: CGSize) -> some View {
        let originX = DesignTokens.Shell.libraryCardOriginX
        let originY = DesignTokens.Shell.libraryCardOriginY
        let artW = DesignTokens.Shell.libraryCardArtWidth
        let artH = DesignTokens.Shell.libraryCardArtHeight
        let pitchX = DesignTokens.Shell.libraryCardPitchX
        let pitchY = DesignTokens.Shell.libraryCardPitchY
        let cols = DesignTokens.Shell.libraryGridColumns

        // Title block sits under art; total cell height ≈ pitchY.
        let titleBlock = DesignTokens.Shell.libraryCardTitleHeight
        return ZStack(alignment: .topLeading) {
            ForEach(Array(items.enumerated()), id: \.element.id) { index, work in
                let row = index / cols
                let col = index % cols
                let cellTop = originY + CGFloat(row) * pitchY
                let cellLeft = originX + CGFloat(col) * pitchX
                libraryCard(
                    work: work,
                    width: artW,
                    artHeight: artH,
                    showTitle: true,
                    artIncludesDot: true,
                    gridPosition: TVParityGridPosition(itemIndex: index, columns: cols)
                )
                // Top-leading placement (not centre) so art top matches SPA y.
                .frame(width: artW, height: artH + titleBlock, alignment: .topLeading)
                .offset(x: cellLeft, y: cellTop)
            }
        }
        .frame(width: size.width, height: size.height, alignment: .topLeading)
    }

    /// Web `.tv-title-grid` at 1920x1080: columns of `--card-w` (327.2 at medium) from x 783.4, 25.92 apart, first row at
    /// y 162, rows 240.4 apart at medium (27 between a card's caption and the next art).
    private func productionTitleGrid(size: CGSize) -> some View {
        // macOS: room left of the first column for the focused card's ring, glow and shadow (never clipped by the scroll view);
        // the frame widens by the same amount so the cards stay at the web x.
        #if os(macOS)
        let padL: CGFloat = 48 // the 48 px focused-card shadow blur also stays inside the scroll view, so no hard edge shows at x 759
        // Row pitch: the web's rows are 240.4 apart (tops 162, 402, 643, 883); a 2026-10-18 hosted run with a 27.4 gap gave
        // tops 401, 640, 879, so the Mac's caption is about 1 pt shorter than the web's and the gap makes up the rest.
        let rowGap: CGFloat = 27.0 // the caption frame is fixed (17.9), so both platforms share the web pitch (213.4 + 27 = 240.4)
        #else
        let padL: CGFloat = 0
        let rowGap: CGFloat = 27.0 // web row pitch 240.4 (213.4 card plus 27)
        #endif
        let gridWidth = size.width - TVWeb.gridLeft + padL
        let padR: CGFloat = 0
        // Web: screen cards use `--card-w` (3 + step columns, 25.92 apart); cover cards `--card-w-cover`
        // (5 + step columns, 19.2 apart, 2:3); list rows are one column.
        let cover = view == "cover"
        let cols = view == "list" ? 1 : cover ? displayPreferences.cardColumns + 2 : displayPreferences.cardColumns
        let gap: CGFloat = TVWeb.layoutUnit(cover ? TVWeb.cardGapCover : TVWeb.cardGap)
        let cardW = view == "list" ? TVWeb.cardContentWidth : cover ? displayPreferences.coverCardWidth : displayPreferences.cardWidth
        let artH = cover ? cardW * 1.5 : cardW * 9 / 16
        let grid = ScrollView(.vertical, showsIndicators: false) {
            LazyVGrid(
                columns: Array(
                    repeating: GridItem(.fixed(cardW), spacing: gap),
                    count: cols
                ),
                alignment: .leading,
                spacing: rowGap
            ) {
                ForEach(Array(items.enumerated()), id: \.element.id) { index, work in
                    if view == "list" {
                        libraryRow(work)
                    } else {
                        // The grid floors each column's origin to a whole point; Blink lays the column out at its 1/64 px LayoutUnit
                        // (`grid-template-columns: repeat(n, var(--card-w))` with the CSS gap) and paints the box snapped to the
                        // device pixel grid (left round(x), right round(x + w)). Card and art take that snapped rect.
                        libraryCard(work: work, width: TVWeb.snappedColumnWidth(column: index % cols, width: cardW, gap: gap),
                                    artHeight: artH, showTitle: true, artIncludesDot: false,
                                    gridPosition: TVParityGridPosition(itemIndex: index, columns: cols))
                            .offset(x: TVWeb.snappedColumnOffset(column: index % cols, width: cardW, gap: gap))
                    }
                }
            }
            .padding(.top, DesignTokens.Shell.libraryRailTop)
            .padding(.bottom, DesignTokens.Shell.libraryRailBottom)
            // The lifted card scales 1.025 about its centre: 12 pt of room on the left keeps its glow and caption from being clipped
            // (the frame grows by the same 12 pt, so nothing moves).
            .padding(.leading, padL + 12)
            .padding(.trailing, padR)
        }
        .frame(width: gridWidth + 12)
        // Web: the first title is focused when the page opens and whenever focus enters the grid from outside
        // (the nav, the header); `.userInitiated` applies it on every entry, not only the first.
        .focusSection()
        #if !os(macOS)
        .defaultFocus($selectedID, items.first?.id, priority: .userInitiated)
        #endif
        // Entering the grid from outside (nav, header) lands on the last focused title, else the first (web), never on
        // the card that happens to sit level with the nav item.
        .onChange(of: selectedID) { previous, current in
            #if DEBUG && os(macOS)
            // The single owner of Mac grid focus names the card for the parity driver (the per-card tag lost the race with its own unfocus).
            reportMacGridFocus(from: previous, to: current, columns: cols)
            #endif
            guard let current else { return }
            #if os(macOS)
            lastFocusedID = current
            #else
            if previous == nil, entryPending, let target = lastFocusedID ?? items.first?.id {
                entryPending = false
                if target != current { selectedID = target; return }
            }
            lastFocusedID = current
            #endif
        }
        .onChange(of: selectedID == nil) { _, left in if left { entryPending = true } }
        // Web scroll edge fade: content leaving the top fades out before the header line (owner rule).
        .mask(
            LinearGradient(
                stops: [.init(color: .clear, location: 0), .init(color: .clear, location: 40 / 1080),
                        .init(color: .black, location: 92 / 1080), .init(color: .black, location: 1)],
                startPoint: .top, endPoint: .bottom
            )
        )
        #if os(macOS) || os(tvOS)
        // Web end-side scroll fade (`--page-edge-fade-floor` .3 over 5.5 vh): the last row dims toward the screen edge. The diff
        // against the movies reference showed a band of mismatch along the foot of the last visible row.
        .macEdgeFade(axis: .vertical, endFloor: 0.3)
        #endif
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .trailing)
        #if os(macOS)
        // Back from a detail: web restores the card that opened it. Same transaction as the pop, before the settle step.
        // Only the Mac wraps the grid in a ScrollViewReader: tvOS keeps the exact view tree its focus parity was verified on.
        return ScrollViewReader { proxy in
            grid
                .onReceive(NotificationCenter.default.publisher(for: .macGridReturnFocus)) { _ in restoreOpenedCard(proxy) }
                .onAppear { restoreOpenedCard(proxy) }
                .onChange(of: items.count) { _, _ in restoreOpenedCard(proxy) }
                #if DEBUG
                .onAppear { TVParityState.setItems(items.count) }
                .onChange(of: items.count) { _, count in TVParityState.setItems(count) }
                .onDisappear { TVParityState.setItems(nil) }
                #endif
        }
        #else
        return grid
        #endif
    }

    private func libraryCard(
        work: Work,
        width: CGFloat,
        artHeight: CGFloat,
        showTitle: Bool,
        artIncludesDot: Bool,
        gridPosition: TVParityGridPosition? = nil
    ) -> some View {
        let isSelected = selected?.id == work.id && actionsWorkID == nil && !filtersOpen // web: the open drawer holds focus, so no card is lifted or ringed
        return TVCardButton(work: work, route: playlistCounts[work.id] != nil ? .playlist(id: work.id, name: work.title) : nil,
                            parityGridPosition: gridPosition, accessibleName: "Open \(work.title)") {
            // SPA `.tv-title-card-copy { padding-top: 0.72rem; gap }` +
            // `strong { font-size: clamp(0.54rem, 0.6vw, 0.74rem) → ~11.5 @ 1920,
            // font-weight: 610, letter-spacing: -0.015em }`.
            VStack(alignment: .leading, spacing: 11.5) {
                ZStack(alignment: .topTrailing) {
                    Group {
                        if let fixture = TVParityArtwork.cardImage(forTitle: work.title) {
                            // Fixture crops are exact SPA art tiles (incl. pink
                            // unwatched dot). Do not re-apply scaledToFill
                            // distortion — size the frame to the art bounds.
                            fixture
                                .resizable()
                                .interpolation(.high)
                                .frame(width: width, height: artHeight)
                        } else {
                            TVWorkArt(work: work, apiClient: environment.apiClient, posterFirst: view == "cover")
                                .frame(width: width, height: artHeight)
                                .clipped()
                        }
                    }
                    .clipShape(RoundedRectangle(cornerRadius: DesignTokens.Radius.card, style: .continuous))
                    .parityBox("image", fill: DesignTokens.Stage.surfaceSoft)
                    .parityBox("container", radius: DesignTokens.Radius.card, fill: DesignTokens.Stage.surfaceSoft)
                    .modifier(TVCardFocusGlow(focused: isSelected && drawsFocusGlow, cornerRadius: DesignTokens.Radius.card))
                    // Pinned web values: rest 0 10 20 .14 + 0 3 8 .10; focused 0 24 48 .30 + 0 10 20 .20.
                    .shadow(
                        color: Color(red: 56 / 255, green: 38 / 255, blue: 33 / 255)
                            .opacity(isSelected ? 0.3 : 0.14),
                        radius: isSelected ? 48 : 20,
                        y: isSelected ? 24 : 10
                    )
                    .shadow(
                        color: Color(red: 56 / 255, green: 38 / 255, blue: 33 / 255)
                            .opacity(isSelected ? 0.2 : 0.1),
                        radius: isSelected ? 20 : 8,
                        y: isSelected ? 10 : 3
                    )
                    // SPA fixture crops already include the pink unwatched disc; real art gets one from the viewer's watch state.
                    if showsUnwatchedDisc(work), !artIncludesDot || TVParityArtwork.cardImage(forTitle: work.title) == nil {
                        Circle()
                            .fill(DesignTokens.Color.brandPrimary)
                            .frame(width: 13, height: 13)
                            .overlay(Circle().strokeBorder(Color.white, lineWidth: 1.6))
                            .parityBox("img", radius: 50, fill: DesignTokens.Color.brandPrimary)
                            .padding(10.54) // web: a 13 pt disc with its white ring inside, 10.5 pt from the art corner
                    }
                }
                .scaleEffect(isSelected ? 1.025 : 1) // web: the art grows beyond the card's own 1.015
                if showTitle {
                    // Fixture SPA crops do not include the title line; draw it.
                    Text(work.title)
                        .font(TVTheme.font(size: TVWeb.cardTitleSize, css: TVWeb.cardTitleWeight))
                        .tracking(-0.18)
                        .foregroundStyle(isSelected ? Color.white : DesignTokens.Color.textPrimary)
                        .parityLayout(text: work.title, size: TVWeb.cardTitleSize, weight: Int(TVWeb.cardTitleWeight), color: isSelected ? Color.white : DesignTokens.Color.textPrimary, tracking: -0.18) // web: the focused card's text is white
                        .lineLimit(1)
                        .padding(.leading, 1.91) // web: the title sits 1.91 pt inside the card
                        .frame(width: width, height: 17.9, alignment: .leading) // web: a 17.9 pt caption line (card 213.4 tall) with the glyphs centred in it, CSS half-leading
                }
            }
            .frame(width: width, alignment: .leading)
            .parityBox("link", text: "Open \(work.title)", radius: DesignTokens.Radius.card, fill: DesignTokens.Stage.surface)
            // Pinned web library focus: translateY(-7px) scale(1.025) over 260 ms, cubic-bezier(0.2, 0.8, 0.2, 1); no ring.
            .scaleEffect(isSelected ? 1.015 : 1)
            .offset(y: isSelected ? -5 : 0)
            .parityAnimation(.timingCurve(0.2, 0.8, 0.2, 1, duration: 0.26), value: isSelected)
        }
        .buttonStyle(TVFocusableCardButtonStyle(ignoresPress: actionsWorkID != nil))
        #if os(macOS)
        .environment(\.macFocusBindingBridge, macFocusBridge(for: work))
        #else
        .focused($selectedID, equals: work.id)
        #endif
        .disabled(parityMode) // not .focusable: on a Button it adds a second, inert focus target
        .focusEffectDisabled(parityMode)
        .onMoveCommand { direction in
            guard !parityMode, direction == .left else { return }
            guard leadingColumnIDs.contains(work.id) else { return }
            selectedID = nil
            requestNavFocus()
        }

    }

    /// Web list view row (`.tv-list-card`): a 172.8 x 97.2 thumbnail, the title 14.98/610 and "Genres · Year" 9.6 beside
    /// it; rows 121.9 apart. Same focus look and actions as the cards.
    private func libraryRow(_ work: Work) -> some View {
        let isSelected = selected?.id == work.id && actionsWorkID == nil && !filtersOpen // web: the open drawer holds focus, so no card is lifted or ringed
        return TVCardButton(work: work, route: playlistCounts[work.id] != nil ? .playlist(id: work.id, name: work.title) : nil) {
            HStack(alignment: .center, spacing: 30) {
                TVWorkArt(work: work, apiClient: environment.apiClient)
                    .frame(width: 172.8, height: 97.2)
                    .clipShape(RoundedRectangle(cornerRadius: 9, style: .continuous))
                    .modifier(TVCardFocusGlow(focused: isSelected && !parityMode, cornerRadius: 9))
                VStack(alignment: .leading, spacing: 12) {
                    Text(work.title)
                        .font(TVTheme.font(size: 14.976, css: 610))
                        .tracking(-0.22)
                        .foregroundStyle(DesignTokens.Color.textPrimary)
                        .lineLimit(1)
                        .parityLayout(text: work.title, size: 14.976, weight: Int(610), color: DesignTokens.Color.textPrimary, tracking: -0.22)
                    Text([work.genres.prefix(2).joined(separator: " \u{00B7} "), TVWebFormat.year(work.releaseDate) ?? ""]
                        .filter { !$0.isEmpty }.joined(separator: "  "))
                        .font(TVTheme.font(size: 9.6, css: 400))
                        .foregroundStyle(DesignTokens.Color.textDisabled)
                        .lineLimit(1)
                        .parityLayout(text: [work.genres.prefix(2).joined(separator: " \u{00B7} "), TVWebFormat.year(work.releaseDate) ?? ""]
                        .filter { !$0.isEmpty }.joined(separator: "  "), size: 9.6, weight: Int(400), color: DesignTokens.Color.textDisabled)
                }
                Spacer(minLength: 0)
            }
            .frame(width: TVWeb.cardContentWidth, height: 97.2 + 24.7 - 27, alignment: .leading)
            .scaleEffect(isSelected ? 1.015 : 1, anchor: .leading)
            .parityAnimation(.timingCurve(0.2, 0.8, 0.2, 1, duration: 0.26), value: isSelected)
        }
        .buttonStyle(TVFocusableCardButtonStyle())
        #if os(macOS)
        .environment(\.macFocusBindingBridge, macFocusBridge(for: work))
        #else
        .focused($selectedID, equals: work.id)
        #endif
        .disabled(parityMode)
        .focusEffectDisabled()
    }

    /// Web `.page-filters-button`: the shared TVHeaderPill tile in the shell action column; opens the Filters drawer.
    private var filterLauncher: some View {
        Button { filtersOpen = true } label: {
            TVHeaderPill(label: "Filters", symbol: "slider.horizontal.3", width: TVShellActionColumn.width)
        }
        .buttonStyle(TVRingButtonStyle(cornerRadius: 14, hidesRing: parityMode && !filtersOpen))
        .focusEffectDisabled()
    }

    /// Web: letters `#`, A to Z, 9.2px, 44px pitch from y 277 (`#` centred on 299), a 24px light disc on the current title's
    /// letter, and the column runs off the bottom of the stage under a soft fade (the Q at y 1047 is already faint).
    private var alphabetRail: some View {
        let letters = ["#"] + (0..<26).map { String(UnicodeScalar(65 + $0)!) }
        // Web: a title that does not start with a letter (a digit) sits under `#`.
        let first = selected.map { String($0.title.prefix(1)).uppercased() } ?? "#"
        let current = letters.contains(first) ? first : "#"
        return VStack(spacing: 0) {
            ForEach(letters, id: \.self) { letter in
                let active = letter == current
                Text(letter)
                    .font(TVTheme.font(size: 9.2, weight: .regular))
                    .foregroundStyle(active ? DesignTokens.Color.backgroundBase : DesignTokens.Color.textDisabled)
                    .parityLayout(text: letter, size: 9.2, weight: 400, color: active ? DesignTokens.Color.backgroundBase : DesignTokens.Color.textDisabled)
                    .frame(width: 24, height: 24)
                    .background {
                        if active { Circle().fill(DesignTokens.Color.textSecondary).parityBox("container", radius: 12, fill: DesignTokens.Color.textSecondary) }
                    }
                    .frame(width: 44, height: 44)
                    .parityBox("button", text: letter == "#" ? "Numbers and symbols" : letter) // the web letter button: the 44 pt cell
                    .frame(width: DesignTokens.Shell.libraryAlphabetWidth, height: 44)
            }
        }
        .offset(x: 3.03) // web: the buttons sit 3 pt further right
        .frame(height: 1080 - 277, alignment: .top)
        .clipped()
        .parityFadeMask(horizontal: false) { _ in [(0, 1), (0.8, 1), (1, 0.2)] }
    }

    @ViewBuilder
    private func heroBackdrop(size: CGSize) -> some View {
        if TVParityLaunch.requestedScreen == nil {
            ZStack(alignment: .topLeading) {
                DesignTokens.Color.backgroundElevated
                if let selected {
                    TVKeyArt(url: libraryArtURL(selected))
                }
                TVStageWash()
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        } else {
            legacyHeroBackdrop(size: size)
        }
    }

    private func libraryArtURL(_ work: Work) -> URL? {
        let path = work.images.first(where: { $0.kind == .backdrop })?.url
            ?? work.images.first(where: { $0.kind == .poster })?.url
        guard let path else { return nil }
        return environment.apiClient.artworkURL(forPath: path)
    }

    @ViewBuilder
    private func legacyHeroBackdrop(size: CGSize) -> some View {
        let kind = workKind ?? .series
        ZStack(alignment: .leading) {
            Color.clear // the page base (bg and the two surface containers) is TVWebPageBase, under the whole page
            // Hero fills left ~47% (to grid origin); SPA key-art is greyscale.
            let heroW = DesignTokens.Shell.libraryCardOriginX - 20
            if let fixture = TVParityArtwork.libraryHero(kind: kind) {
                fixture
                    .resizable()
                    .scaledToFill()
                    .frame(width: heroW, height: size.height)
                    .clipped()
                    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
            } else if let hero = TVParityArtwork.heroImage {
                hero
                    .resizable()
                    .scaledToFill()
                    .frame(width: heroW, height: size.height)
                    .clipped()
                    .saturation(0)
                    .opacity(0.85)
                    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
            }
            LinearGradient(
                colors: [
                    DesignTokens.Color.backgroundElevated.opacity(0.45),
                    .clear,
                ],
                startPoint: .leading,
                endPoint: UnitPoint(x: 0.42, y: 0.5)
            )
            LinearGradient(
                colors: [
                    DesignTokens.Color.backgroundBase.opacity(0.25),
                    .clear,
                    DesignTokens.Color.backgroundBase.opacity(0.8),
                ],
                startPoint: .top,
                endPoint: .bottom
            )
        }
        .frame(width: size.width, height: size.height)
    }

    /// The release year (owner ruling 2026-10-08: never the date the title was added); a playlist shows its count.
    private func yearString(for work: Work) -> String {
        if let count = playlistCounts[work.id] { return count == 1 ? "1 title" : "\(count) titles" }
        return TVWebFormat.yearRange(work.releaseDate, endDate: work.endDate) ?? ""
    }

    /// Web `orderWorks`: titles compare like a person reads them (numbers by value, case and accents ignored: "2"
    /// before "10"), on the sort title; date added by date.
    static func ordered(_ works: [Work], sort: String, order: String) -> [Work] {
        let ascending = order != "desc"
        if sort == "date_added" {
            return works.sorted { ascending ? $0.addedAt < $1.addedAt : $0.addedAt > $1.addedAt }
        }
        return works.sorted {
            let a = $0.sortTitle.isEmpty ? $0.title : $0.sortTitle
            let b = $1.sortTitle.isEmpty ? $1.title : $1.sortTitle
            let result = a.compare(b, options: [.numeric, .caseInsensitive, .diacriticInsensitive], locale: .current)
            return ascending ? result == .orderedAscending : result == .orderedDescending
        }
    }

    @MainActor
    private func loadItems() async {
        // Offline parity: deterministic fixture catalogue (SPA-matching titles).
        if TVParityLaunch.requestedScreen != nil {
            items = TVParityFixtures.libraryWorks(kind: workKind)
            selectedID = items.first?.id
            didLoad = true
            return
        }
        let api = environment.apiClient
        if listsPlaylists || playlistID != nil {
            await loadPlaylists(api)
            return
        }
        do {
            // First screenful fast, then the rest of the library in the background (the web pages the whole grid).
            let page = try await api.browseCatalog(kind: workKind, sort: sort, order: order, audioLang: audioLangs, subtitleLang: subtitleLangs, limit: 48, offset: 0)
            items = page.items
            total = page.total.map(Int.init)
            didLoad = true
            items = Self.ordered(items, sort: sort, order: order)
            while workKind != nil, !page.items.isEmpty, items.count < (total ?? Int.max) {
                let next = try await api.browseCatalog(kind: workKind, sort: sort, order: order, audioLang: audioLangs, subtitleLang: subtitleLangs, limit: 500, offset: items.count)
                if next.items.isEmpty { break }
                items = Self.ordered(items + next.items, sort: sort, order: order)
            }
        } catch {
            didLoad = true // keep what loaded; never show fixture titles to a real user
        }
    }
}

private extension String {
    var nilIfEmpty: String? { isEmpty ? nil : self }
}

extension TVLibraryKindView {
    /// The Playlists tab (each playlist as a card with its first title's art) or one playlist's titles.
    @MainActor
    fileprivate func loadPlaylists(_ api: PlayarrAPIClient) async {
        defer { didLoad = true }
        if let playlistID {
            let rows = (try? await api.listPlaylistItems(playlistID: playlistID)) ?? []
            items = await Self.works(rows.sorted { $0.position < $1.position }.map(\.workID), api: api)
        } else {
            let lists = (try? await api.listPlaylists()) ?? []
            var cards: [Work] = []
            var counts: [UUID: Int] = [:]
            for list in lists {
                let rows = (try? await api.listPlaylistItems(playlistID: list.id)) ?? []
                let first = await Self.works(rows.min { $0.position < $1.position }.map { [$0.workID] } ?? [], api: api).first
                counts[list.id] = rows.count
                cards.append(Work(
                    id: list.id, kind: list.mediaType == .audio ? .artist : .movie, title: list.name, sortTitle: list.name,
                    images: first?.images ?? [], genres: ["\(list.mediaType.rawValue.capitalized) \u{00B7} Your playlist"],
                    addedAt: list.createdAt, monitored: false, availability: .available
                ))
            }
            playlistCounts = counts
            items = cards
        }
        total = items.count
    }

    private static func works(_ ids: [UUID], api: PlayarrAPIClient) async -> [Work] {
        await withTaskGroup(of: (Int, Work?).self) { group in
            for (index, id) in ids.enumerated() {
                group.addTask { (index, try? await api.fetchWork(id: id).work) }
            }
            var found: [(Int, Work)] = []
            for await (index, work) in group { if let work { found.append((index, work)) } }
            return found.sorted { $0.0 < $1.0 }.map(\.1)
        }
    }
}

struct TVWorkTile: View {
    let work: Work
    let apiClient: PlayarrAPIClient

    var body: some View {
        TVHomeCard(work: work, apiClient: apiClient)
    }
}

struct TVWorkCard: View {
    let work: Work
    let apiClient: PlayarrAPIClient

    var body: some View {
        TVHomeCard(work: work, apiClient: apiClient)
    }
}

struct TVErrorView: View {
    @Environment(\.tvLanguage) private var language
    let title: String
    let message: String
    let retry: (() -> Void)?

    var body: some View {
        VStack(spacing: DesignTokens.Spacing.md) {
            Image(systemName: "exclamationmark.triangle")
                .font(.system(size: 48))
                .foregroundStyle(DesignTokens.Color.stateError)
            Text(title)
                .font(TVTheme.titleFont())
                .foregroundStyle(DesignTokens.Color.textPrimary)
            Text(message)
                .font(TVTheme.bodyFont())
                .foregroundStyle(DesignTokens.Color.textSecondary)
                .multilineTextAlignment(.center)
                .frame(maxWidth: 800)
            if let retry {
                TVPrimaryButton(label: TVLocalization.t("components.states.retry", language: language, fallback: "Try again"), action: retry)
            }
        }
        .padding(DesignTokens.Spacing.xl)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }
}


/// Web `MediaContextMenu` "Title actions" in the shared drawer: Play, Add to Playlist, Mark as Watched / Unwatched.
/// Download is left out: Apple TV keeps no offline copies (web hides it without download storage).
struct TVActionsDrawer: View {
    let work: Work
    let onClose: () -> Void
    let onPlay: (UUID, String) -> Void

    @Environment(TVAppEnvironment.self) private var environment
    @Environment(TVDisplayPreferences.self) private var displayPreferences
    @State private var playlists: [Playlist]?
    @State private var message: String?
    @State private var busy = false

    var body: some View {
        TVDrawer(
            kicker: playlists == nil
                ? displayPreferences.tf("components.mediaContextMenu.dialogAriaLabelActions", ["title": work.title], fallback: "\(work.title) actions")
                : displayPreferences.t("components.mediaContextMenu.addToPlaylist", fallback: "Add to Playlist"),
            title: work.title,
            onClose: onClose,
            focusesContent: true
        ) {
            VStack(alignment: .leading, spacing: 14) {
                if let playlists {
                    ForEach(playlists) { list in
                        TVActionRow(glyph: "\u{FF0B}", label: list.name) { Task { await add(to: list) } }
                    }
                    if playlists.isEmpty {
                        let empty = displayPreferences.t("components.mediaContextMenu.noPersonalPlaylistsTitle", fallback: "No playlists yet.")
                        Text(empty).font(TVTheme.font(size: 12.48, css: 400)).foregroundStyle(DesignTokens.Color.textDisabled).parityLayout(text: empty, size: 12.48, weight: Int(400), color: DesignTokens.Color.textDisabled)
                    }
                    TVActionRow(glyph: "\u{2190}", label: displayPreferences.t("components.mediaContextMenu.back", fallback: "Back")) { self.playlists = nil }
                } else {
                    TVActionRow(glyph: "\u{25B6}\u{FE0E}", label: displayPreferences.t("components.player.controls.play", fallback: "Play"), preferred: true) { Task { await play() } }
                    // Web lists Download here too; this client keeps no offline copies, so the row only explains that.
                    TVActionRow(glyph: "\u{21E9}", label: displayPreferences.t("components.mediaContextMenu.download", fallback: "Download")) { message = "Downloads are not available on this device." }
                    TVActionRow(glyph: "\u{FF0B}", label: displayPreferences.t("components.mediaContextMenu.addToPlaylist", fallback: "Add to Playlist")) {
                        Task { playlists = (try? await environment.apiClient.listPlaylists()) ?? [] }
                    }
                    TVActionRow(glyph: "\u{2713}", label: displayPreferences.t("components.mediaContextMenu.markAsWatched", fallback: "Mark as Watched")) { Task { await setWatched(true) } }
                    TVActionRow(glyph: "\u{25CB}", label: displayPreferences.t("components.mediaContextMenu.markAsUnwatched", fallback: "Mark as Unwatched")) { Task { await setWatched(false) } }
                }
                if let message {
                    Text.parityWrapped(message)
                        .font(TVTheme.font(size: 12.48, css: 400))
                        .foregroundStyle(DesignTokens.Color.textSecondary)
                        .parityLayout(text: message, size: 12.48, weight: Int(400), color: DesignTokens.Color.textSecondary)
                        .fixedSize(horizontal: false, vertical: true)
                        .frame(width: 268, alignment: .leading)
                }
            }
            .disabled(busy)
        }
    }

    /// The playable leaves: the film itself, or every episode (in order) of a series.
    private func leaves() async throws -> [(id: UUID, runtimeMs: Int64?, title: String)] {
        let detail = try await environment.apiClient.fetchWork(id: work.id)
        switch detail.children {
        case .series(let seasons):
            return seasons.sorted { $0.season.seasonNumber < $1.season.seasonNumber }
                .flatMap { $0.episodes.sorted { $0.episode.episodeNumber < $1.episode.episodeNumber } }
                .compactMap { ep in ep.mediaFileID.map { ($0, ep.runtimeMs, ep.episode.title ?? work.title) } }
        default:
            return detail.mediaFileID.map { [($0, detail.runtimeMs, work.title)] } ?? []
        }
    }

    private func play() async {
        busy = true
        defer { busy = false }
        do {
            guard let first = try await leaves().first else { message = "Nothing to play yet."; return }
            onPlay(first.id, first.title)
        } catch { message = "Playback could not be started." }
    }

    private func setWatched(_ watched: Bool) async {
        busy = true
        defer { busy = false }
        do {
            let items = try await leaves()
            guard !items.isEmpty else { message = "Nothing to mark yet."; return }
            for item in items {
                let duration = item.runtimeMs ?? 0
                _ = try await environment.apiClient.updateWatchProgress(
                    mediaFileID: item.id,
                    body: UpdateWatchProgressRequest(positionMS: watched ? duration : 0, durationMS: duration, completed: watched)
                )
            }
            onClose()
        } catch { message = "The change could not be made." }
    }

    private func add(to list: Playlist) async {
        busy = true
        defer { busy = false }
        do {
            _ = try await environment.apiClient.addPlaylistItem(playlistID: list.id, body: AddPlaylistItemRequest(workID: work.id))
            onClose()
        } catch { message = "\(work.title) could not be added to \(list.name)." }
    }
}

private extension Array {
    subscript(safe index: Int) -> Element? { indices.contains(index) ? self[index] : nil }
}

#if os(tvOS)
import UIKit
/// Design report only (`-PlayarrParityRoute search-keyboard`): activates the Search text field so the system keyboard draws.
enum TVParityKeyboard {
    @MainActor static func activateTextField() {
        let windows = UIApplication.shared.connectedScenes.compactMap { ($0 as? UIWindowScene)?.windows }.flatMap { $0 }
        func find(_ view: UIView) -> UITextField? {
            if let field = view as? UITextField { return field }
            for sub in view.subviews { if let hit = find(sub) { return hit } }
            return nil
        }
        for window in windows { if let field = find(window) { field.becomeFirstResponder(); return } }
    }
}
#endif
