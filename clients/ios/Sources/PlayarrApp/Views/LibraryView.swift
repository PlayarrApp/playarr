import PlayarrKit
import SwiftUI
import UIKit

enum LibraryFocusMetrics {
    static let tabletCardScale: CGFloat = 1.015
    static let tabletArtworkScale: CGFloat = 1.025
    static let tabletLift: CGFloat = -5
}

struct LibraryView: View {
    @State private var viewModel: LibraryViewModel
    @EnvironmentObject private var localization: PlayarrLocalizationStore
    /// Hardware-keyboard focus (Tab and arrows): the ring follows it, and starts on the first card as on the web.
    @FocusState private var focusedWork: UUID?
    /// Arrow keys move this card index in the phone grid; the ring and the scroll follow it.
    @State private var keyIndex: Int?
    @State private var visibleWorkID: UUID?
    @State private var alphabetJumpTask: Task<Void, Never>?
    @FocusState private var gridKeys: Bool
    let apiClient: PlayarrAPIClient
    let downloadRepository: DownloadRepository
    let title: String
    @Environment(\.playarrGoHome) private var goHome
    @AppStorage(PlayarrArtworkPrefs.sizeKey) private var artworkSize = "medium"
    @State private var showingFilters = false
    /// Focus for the search field; the design report route `search-keyboard` sets it so the software keyboard shows.
    @FocusState private var searchFocused: Bool
    /// Works this profile has watched or part-watched (an explicit unseen row does not count, as on web); a grid card for any other work shows the web's unseen dot.
    @State private var progressedWorkIDs: Set<UUID>?
    @State private var filtersOpen = false
    @State private var downloadTarget: Work?
    @Environment(\.colorScheme) private var scheme
    @State private var actionsWork: Work?
    /// Web moves focus into an open drawer, so no grid card keeps its focus ring or lift behind it.
    private var drawerOpen: Bool { showingFilters || actionsWork != nil }
    @State private var openWork: Work?
    private var isPhoneIdiom: Bool { UIDevice.current.userInterfaceIdiom == .phone }

    init(kind: WorkKind?, apiClient: PlayarrAPIClient, downloadRepository: DownloadRepository, title: String? = nil, initialQuery: String? = nil) {
        let viewModel = LibraryViewModel(apiClient: apiClient)
        if let initialQuery { viewModel.searchText = initialQuery }
        viewModel.selectedKind = kind
        viewModel.isSearchMode = kind == nil
        _viewModel = State(initialValue: viewModel)
        #if DEBUG
        _showingFilters = State(initialValue: ParityLaunch.screen == "filters")
        if ParityLaunch.covers { viewModel.viewMode = .cover }
        #endif
        self.apiClient = apiClient
        self.downloadRepository = downloadRepository
        self.title = title ?? kind?.displayName ?? "Search"
    }

    init(viewModel: LibraryViewModel, apiClient: PlayarrAPIClient, downloadRepository: DownloadRepository) {
        _viewModel = State(initialValue: viewModel)
        self.apiClient = apiClient
        self.downloadRepository = downloadRepository
        self.title = viewModel.selectedKind?.displayName ?? "Library"
    }

    var body: some View {
        Group {
            if viewModel.isSearchMode && UIDevice.current.userInterfaceIdiom == .phone {
                phoneSearch
            } else if viewModel.isSearchMode {
                padSearch
            } else {
            switch viewModel.loadState {
            case .idle, .loading:
                PlayarrLoadingView(title: viewModel.searchText.isEmpty ? localization.tf("pages.library.loadingLabel", ["label": title.lowercased()], fallback: "Loading \(title.lowercased())…") : localization.t("pages.search.loadingEllipsis", fallback: "Searching…"))
            case .failed(let message):
                PlayarrFailureView(title: localization.tf("pages.library.errorTitle", ["plural": title.lowercased()], fallback: "Couldn’t load \(title.lowercased())"), message: message) {
                    Task { await viewModel.load() }
                }
            case .empty:
                stage { emptyState }
            case .loaded:
                stage { libraryContent }
            }
            }
        }
        .task {
            if case .idle = viewModel.loadState { await viewModel.load() }
            if progressedWorkIDs == nil {
                progressedWorkIDs = Set(((try? await apiClient.listWatchProgress()) ?? []).filter { $0.state != .unseen }.map(\.workID))
            }
            #if DEBUG
            // Parity "actions": the first card's actions sheet, which a long press opens.
            if ParityLaunch.screen == "actions", actionsWork == nil { actionsWork = viewModel.works.first }
            // Design report "search-keyboard": focus the field once the screen has laid out, so the software keyboard shows.
            if ParityLaunch.focusesSearchField {
                try? await Task.sleep(nanoseconds: 1_500_000_000)
                searchFocused = true
            }
            #endif
        }
        // The drawer is modal: the page behind it is not reachable (VoiceOver included) while it is open.
        .accessibilityHidden(showingFilters || actionsWork != nil)
        .navigationBarHidden(true)
        #if DEBUG
        .parityScreenLoad(parityLoadState)
        #endif
        .overlay {
            // Phones: a full-page panel; iPad: the web tablet's 360 pt drawer on the right.
            HStack(spacing: 0) {
                if !isPhoneIdiom { Spacer(minLength: 0) }
                if showingFilters {
                    WMLibraryFiltersPanel(viewModel: viewModel) { showingFilters = false; Task { await viewModel.load() } }
                        .frame(maxWidth: isPhoneIdiom ? .infinity : 360)
                        .parityCoverLayer()
                } else if let work = actionsWork {
                    WMTitleActionsPanel(
                        work: work, apiClient: apiClient,
                        onPlay: { actionsWork = nil; openWork = work },
                        onDownload: { actionsWork = nil; downloadTarget = work },
                        onClose: { actionsWork = nil }
                    )
                    .frame(maxWidth: isPhoneIdiom ? .infinity : 360)
                    .parityCoverLayer()
                }
            }
        }
        .navigationDestination(isPresented: Binding(get: { openWork != nil }, set: { if !$0 { openWork = nil } })) {
            if let work = openWork {
                WorkDetailView(viewModel: WorkDetailViewModel(apiClient: apiClient, workID: work.id), apiClient: apiClient, downloadRepository: downloadRepository)
            }
        }
        .sheet(item: $downloadTarget) { work in
            WorkDownloadSheet(work: work, apiClient: apiClient, downloadRepository: downloadRepository)
        }
    }

    #if DEBUG
    private var parityLoadState: ParityScreenLoad {
        switch viewModel.loadState {
        case .loaded, .empty:
            if ParityLaunch.screen == "actions", actionsWork == nil { return .loading }
            return .ready
        case .failed: return .failed
        case .idle, .loading: return .loading
        }
    }
    #endif

    private struct SearchChip: Identifiable {
        let label: String
        let scope: LibraryViewModel.SearchScope
        let x: CGFloat
        let width: CGFloat
        var id: String { label }
    }

    private static let searchChips: [SearchChip] = [
        SearchChip(label: "All", scope: .all, x: 72, width: 35),
        SearchChip(label: "Movies", scope: .movie, x: 112, width: 48),
        SearchChip(label: "Series", scope: .series, x: 168, width: 44),
        SearchChip(label: "Playlists", scope: .playlist, x: 218, width: 51),
    ]

    private func localizedSearchChipLabel(_ scope: LibraryViewModel.SearchScope) -> String {
        switch scope {
        case .all: localization.t("pages.search.all", fallback: "All")
        case .movie: localization.t("pages.search.filterTypeMovies", fallback: "Movies")
        case .series: localization.t("pages.search.filterTypeSeries", fallback: "Series")
        case .artist: localization.t("pages.search.filterTypeMusic", fallback: "Music")
        case .site: localization.t("pages.search.filterTypeSites", fallback: "Sites")
        case .playlist: localization.t("pages.search.filterTypePlaylists", fallback: "Playlists")
        }
    }

    /// Web mobile search: pill field, filter chip, type chips and a two-column
    /// result grid (numbers from the web layout dump).
    private var phoneSearch: some View {
        ZStack(alignment: .topLeading) {
            WM.page
            WMKeyArt(work: viewModel.works.first, apiClient: apiClient, lightOpacity: 0.41, webMask: true)
            ScrollView(.vertical) {
                ZStack(alignment: .topLeading) {
                    HStack(spacing: 12) {
                        WMIconView(icon: .search, color: WM.muted, size: 16)
                        TextField("", text: $viewModel.searchText, prompt: Text(localization.t("pages.search.title", fallback: "Search")).foregroundColor(WM.muted))
                            .font(WM.font(16, 400))
                            .foregroundStyle(WM.ink)
                            .parityToggle()
                            .accessibilityAddTraits(.isSearchField)
                            .textInputAutocapitalization(.never)
                            .autocorrectionDisabled()
                            .submitLabel(.search)
                            .accessibilityIdentifier("search-field")
                            .focused($searchFocused)
                            .onSubmit { Task { await viewModel.load() } }
                            .onChange(of: viewModel.searchText) { _, value in
                                if value.isEmpty { Task { await viewModel.load() } }
                            }
                    }
                    .padding(.leading, 15)
                    .padding(.trailing, 16)
                    .frame(width: 358, height: 50)
                    .background(WM.chip, in: Capsule())
                    .overlay(Capsule().stroke(WM.pink.opacity(0.7), lineWidth: 2))
                    .shadow(color: WM.pink.opacity(0.22), radius: 5)
                    .offset(x: 16, y: 90)

                    Button { withAnimation { filtersOpen.toggle() } } label: {
                        HStack(spacing: 10) {
                            Image(systemName: "slider.horizontal.3")
                                .font(.system(size: 11, weight: .semibold))
                                .foregroundStyle(WM.pink)
                            WMText(localization.t("pages.search.filters", fallback: "Filters"), 8, 760, lh: 12)
                            WMText("\(localizedSearchChipLabel(viewModel.searchScope))\(localization.t("pages.search.libraryFilterAll", fallback: " · All libraries"))", 6.72, 400, color: WM.muted, lh: 10.08)
                        }
                        .padding(.leading, 25)
                        .frame(width: 145, height: 42, alignment: .leading)
                        .background(WM.chip.opacity(0.66), in: Capsule())
                        .wmChipShadow()
                    }
                    .parityButtonStyle(.plain)
                    .offset(x: 16, y: 150)

                    if filtersOpen {
                    WMText("Type", 6.72, 740, color: WM.muted, lh: 10.08).offset(x: 16, y: 188)
                    ForEach(Self.searchChips) { chip in
                        let active = viewModel.searchScope == chip.scope
                        Button {
                            viewModel.searchScope = chip.scope
                            Task { await viewModel.load() }
                        } label: {
                            WMText(chip.label, 7.04, 680, color: active ? WM.ink : WM.muted, lh: 10.56)
                                .frame(width: chip.width, height: active ? 33 : 31)
                                .background(
                                    active ? WM.adaptive(light: (226, 214, 218), dark: (64, 33, 43)) : WM.ink.opacity(0.06),
                                    in: Capsule()
                                )
                        }
                        .parityButtonStyle(.plain)
                        .offset(x: chip.x, y: active ? 183 : 184)
                    }
                    }

                    VStack(alignment: .leading, spacing: 0) {
                        LazyVGrid(
                            columns: [
                                GridItem(.fixed(173), spacing: 12, alignment: .top),
                                GridItem(.fixed(173), spacing: 12, alignment: .top),
                            ],
                            alignment: .leading,
                            spacing: 22
                        ) {
                            ForEach(Array(viewModel.works.enumerated()), id: \.element.id) { index, work in
                                NavigationLink {
                                    WorkDetailView(
                                        viewModel: WorkDetailViewModel(apiClient: apiClient, workID: work.id),
                                        apiClient: apiClient,
                                        downloadRepository: downloadRepository
                                    )
                                } label: {
                                    WMSearchCard(work: work, apiClient: apiClient, focused: focusedWork.map { $0 == work.id } ?? false)
                                }
                                .parityButtonStyle(.plain)
                                .focusable()
                                .focused($focusedWork, equals: work.id)
                                .focusEffectDisabled()
                                .accessibilityIdentifier("search-work-\(work.id.uuidString)")
                                .accessibilityLabel(work.title)
                            }
                        }
                        .padding(.leading, 16)
                        .padding(.top, 30)
                        if case .loaded = viewModel.loadState {
                            WMText("OTHER SOURCES", 8, 720, color: WM.muted, lh: 12, ls: 0.56)
                                .padding(.leading, 16).padding(.top, 19.5)
                            WMText("Nothing found in other sources.", 8.8, 400, color: WM.muted, lh: 13.2)
                                .padding(.leading, 16).padding(.top, 12)
                        }
                    }
                    .offset(y: 321)
                }
                .frame(maxWidth: .infinity, minHeight: 844, alignment: .topLeading)
                .padding(.bottom, 130)
            }
            .scrollIndicators(.hidden)
            .keepInsideSafeArea()

            ZStack(alignment: .topLeading) {
                PlayarrBackButton(action: goHome)
                    .offset(x: PlayarrPageTokens.gutter, y: PlayarrPageTokens.headerTop)
                WMText("Search", 21.6, 580, lh: 32.4, ls: -0.972, role: "heading")
                    .offset(x: 70, y: WM.topInset + 7.8)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        }
        .ignoresSafeArea(edges: .vertical)
        .ignoresSafeArea(.keyboard) // the keyboard never shifts or scrolls this fixed layout
        .parityFill(WM.page) // the page fill this screen draws first (`WM.page` at the bottom of the stack)
        .webGutter()
    }

    /// Web tablet search (measured at 1366 pt): Back circle, title at x 181, a 423 x 68 pill with the search icon and
    /// placeholder, a two-line hint, the Filters tile at the right edge and, in the right-hand pane, the results or the
    /// "Start typing to search." empty state (a 109 pt circle with the zoom-out glyph).
    private var padSearch: some View {
        GeometryReader { proxy in
            let s = proxy.size.width / 1366
            ZStack(alignment: .topLeading) {
                WMPageFill()
                if viewModel.works.isEmpty || viewModel.searchText.isEmpty {
                    Circle()
                        .fill(WM.chip)
                        .overlay(Circle().stroke(PlayarrStyle.line, lineWidth: 1))
                        .overlay(Image(systemName: "minus.magnifyingglass").font(.system(size: 30, weight: .light)).foregroundStyle(WM.pink).parityToggle())
                        .frame(width: 109.27 * s, height: 109.27 * s)
                        .offset(x: 783.25 * s, y: 303.55 * s)
                    WMText("Start typing to search.", 12.02, 600, lh: 16)
                        .offset(x: 925.3 * s, y: 350.17 * s)
                } else {
                    libraryContent
                        .padding(.leading, 519 * s)
                        .padding(.top, 140 * s)
                }
                PlayarrBackButton(action: goHome).offset(x: 120.84 * s, y: 53.23 * s)
                WMText("Search", 23.91 * s, 580, lh: 32, ls: -1, role: "heading")
                    .offset(x: 181.23 * s, y: 59.23 * s)
                HStack(spacing: 9.55 * s) {
                    WMIconView(icon: .search, color: WM.muted, size: 19.11)
                    TextField("", text: $viewModel.searchText, prompt: Text("Search your libraries and playlists").foregroundColor(WM.muted))
                        .font(WM.font(12.57, 400))
                        .foregroundStyle(WM.ink)
                        .parityToggle()
                        .accessibilityAddTraits(.isSearchField)
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled()
                        .submitLabel(.search)
                        .accessibilityIdentifier("search-field")
                        .focused($searchFocused)
                        .onSubmit { Task { await viewModel.load() } }
                        .onChange(of: viewModel.searchText) { _, value in
                            if value.isEmpty { Task { await viewModel.load() } }
                        }
                }
                .padding(.leading, 20.11 * s)
                .padding(.trailing, 16 * s)
                .frame(width: 423.45 * s, height: 68.3 * s)
                .background(WM.chip, in: Capsule())
                .overlay(Capsule().stroke(PlayarrStyle.line, lineWidth: 1))
                .offset(x: 120.84 * s, y: 163.83 * s)
                Text("Find any available movie, series, artist or playlist.")
                    .wm(9.92, 400, color: WM.muted)
                    .lineSpacing(5)
                    .frame(width: 190 * s, alignment: .leading)
                    .offset(x: 120.84 * s, y: 283.31 * s)
                HStack {
                    Spacer()
                    PlayarrHeaderPill(label: "Filters", systemImage: "slider.horizontal.3") { showingFilters = true }
                }
                .padding(.trailing, 8.9 * s).offset(y: 143.36 * s)
            }
            .frame(width: proxy.size.width, height: proxy.size.height, alignment: .topLeading)
        }
        .ignoresSafeArea(edges: .vertical)
        .parityFill(PlayarrStyle.surface)
        .webGutter()
    }

    private func scopeLabel(_ scope: LibraryViewModel.SearchScope) -> String {
        switch scope {
        case .all: "All"
        case .movie: "Movies"
        case .series: "Series"
        case .site: "Sites"
        case .artist: "Music"
        case .playlist: "Playlists"
        }
    }

    private func stage<Content: View>(@ViewBuilder content: @escaping () -> Content) -> some View {
        GeometryReader { proxy in
            let phone = PlayarrLayout.isPhone(proxy.size)
            ZStack(alignment: .topLeading) {
                let preview = LibraryOverlayParity.previewWork(
                    actionsWork: actionsWork,
                    focusedWork: viewModel.works.first(where: { $0.id == focusedWork }),
                    works: viewModel.works
                )
                if !phone, let preview {
                    PlayarrArtwork(work: preview, kind: .backdrop, apiClient: apiClient)
                        .frame(width: proxy.size.width * 0.52, height: proxy.size.height)
                        .parityClipped() // scaledToFill art overflowed the frame and drew a grey band over the grid
                        .parityOpacity(scheme == .dark ? 0.1 : 0.04) // web light: the preview art is nearly invisible on the white page
                        .overlay {
                            LinearGradient(
                                colors: [PlayarrStyle.surface.opacity(0.2), PlayarrStyle.surface],
                                startPoint: .leading,
                                endPoint: .trailing
                            )
                        }
                    previewCopy(preview, viewportWidth: proxy.size.width)
                        .frame(width: proxy.size.width * 0.24, alignment: .leading)
                        .padding(.leading, proxy.size.width * 0.088)
                        .padding(.top, proxy.size.height * 0.24)
                        .zIndex(2)
                }

                content().zIndex(1)

                if phone && !viewModel.isSearchMode {
                    WMLibraryHeader(
                        title: title,
                        detail: "\((viewModel.total ?? Int64(viewModel.works.count)).formatted(.number.grouping(.automatic))) \(viewModel.selectedKind == .artist ? "artists" : "titles")",
                        onBack: goHome,
                        onFilters: { showingFilters = true }
                    )
                    .zIndex(3)
                } else if !phone && title != "Search" {
                    tabletHeader(proxy: proxy).zIndex(3)
                } else {
                    pageHeading(phone: phone, proxy: proxy).zIndex(3)
                }
            }
            .frame(width: proxy.size.width, height: proxy.size.height)
        }
        .background(WMPageFill())
        .parityFill(PlayarrStyle.surface)
        .ignoresSafeArea(edges: .vertical)
        .webGutter()
    }

    private var libraryContent: some View {
        GeometryReader { proxy in
            if PlayarrLayout.isPhone(proxy.size) && !viewModel.isSearchMode && viewModel.viewMode != .coverFlow {
                phoneGrid
            } else {
                stageLibraryContent
            }
        }
    }

    /// Web mobile library: two 173x97 columns under the page header.
    private var phoneGrid: some View {
        ScrollViewReader { proxy in
            ZStack(alignment: .topLeading) {
                WMKeyArt(work: viewModel.works.first, apiClient: apiClient, lightOpacity: 0)
                phoneGridScroll
                alphabetRail(proxy)
            }
        }
        .ignoresSafeArea(edges: .vertical)
        .webGutter()
    }

    /// Web tablet letter rail: 44 pt targets that scroll when the 27 letters do not fit (the first 16 show).
    private func tabletAlphabetRail(_ proxy: ScrollViewProxy, height: CGFloat) -> some View {
        let displayedLetters = LibraryViewModel.alphabetLetters(order: viewModel.order)
        let activeWork = visibleWorkID.flatMap { id in viewModel.works.first { $0.id == id } }
            ?? focusedWork.flatMap { id in viewModel.works.first { $0.id == id } }
            ?? viewModel.works.first
        let activeLetter = activeWork.map(LibraryViewModel.alphabetLetter(for:)) ?? "#"
        return ScrollView(.vertical) {
            VStack(spacing: 0) {
                ForEach(displayedLetters, id: \.self) { letter in
                    ZStack {
                        if letter == activeLetter { Circle().fill(WM.ink.opacity(0.78)).frame(width: 20, height: 20) }
                        Text(letter).wm(8.8, 700, color: letter == activeLetter ? PlayarrStyle.background : WM.muted, text: letter).foregroundStyle(letter == activeLetter ? PlayarrStyle.background : WM.muted)
                            .parityFill(WM.ink.opacity(0.78), when: letter == activeLetter) // the circle behind the active letter
                    }
                    .frame(width: 44, height: 44)
                    .contentShape(Rectangle())
                    .onTapGesture {
                        alphabetJumpTask?.cancel()
                        alphabetJumpTask = Task {
                            guard let first = await viewModel.firstWork(atOrAfterAlphabetLetter: letter) else { return }
                            guard !Task.isCancelled else { return }
                            focusedWork = first.id
                            proxy.scrollTo(first.id, anchor: .center)
                        }
                    }
                }
            }
        }
        .scrollIndicators(.hidden)
        .frame(width: 44, height: max(0, height))
    }

    /// Web phone letter rail: 27 letters share the height between the page header and the bottom nav, in the 15 pt gutter.
    private func alphabetRail(_ proxy: ScrollViewProxy) -> some View {
        let letters = ["#"] + "ABCDEFGHIJKLMNOPQRSTUVWXYZ".map(String.init)
        let activeLetter: String? = nil // touch refs show no focused letter
        return GeometryReader { geo in
            ScrollView(.vertical) { VStack(spacing: 0) {
                ForEach(letters, id: \.self) { letter in
                    ZStack {
                        if letter == activeLetter {
                            // The web focus ring on the focused tile's letter (measured at 3x): 22 pt ink disc, 2 pt page-colour gap, 2.2 pt pink ring, centre 1 pt lower than the letter.
                            Circle().fill(WM.ink).frame(width: 22, height: 22).offset(y: 1)
                            Circle().stroke(PlayarrStyle.background, lineWidth: 2).frame(width: 24, height: 24).offset(y: 1)
                            Circle().stroke(WM.pink, lineWidth: 2.2).frame(width: 28, height: 28).offset(y: 1)
                        }
                        Text(letter).wm(8.96, 700, color: letter == activeLetter ? PlayarrStyle.background : WM.muted, text: letter)
                            .foregroundStyle(letter == activeLetter ? PlayarrStyle.background : WM.muted)
                    }
                    .frame(width: 44).frame(height: 25.27)
                    .contentShape(Rectangle())
                    .accessibilityElement(children: .combine)
                    .accessibilityLabel(letter == "#" ? "Numbers and symbols" : letter)
                    .accessibilityAddTraits(.isButton)
                    .onTapGesture {
                        let first = viewModel.works.first { work in
                            let initial = work.title.first.map { String($0).uppercased() } ?? "#"
                            return letter == "#" ? !("A"..."Z").contains(initial) : initial == letter
                        }
                        if let first { withAnimation { proxy.scrollTo(first.id, anchor: .top) } }
                    }
                }
            } }
            .scrollIndicators(.hidden)
            .frame(width: 44, height: max(0, geo.size.height - 90 - 84), alignment: .top)
            .offset(x: geo.size.width - 48, y: 86.9)
        }
    }

    private func phoneGridFocused(index: Int) -> Bool {
        #if DEBUG
        switch ParityLaunch.focus {
        case "last": return index == viewModel.works.count - 1
        case "top": return index == 1
        case "first": return index == 0
        default: break
        }
        #endif
        return false // a touch web page draws no focus ring (refs recaptured with focus blurred)
    }

    private var phoneGridScroll: some View {
        ScrollViewReader { reader in
        ScrollView(.vertical) {
            LazyVGrid(
                columns: Array(repeating: GridItem(.fixed(WMLibraryCard.width), spacing: 12, alignment: .top), count: WMArtwork.columns),
                alignment: .leading,
                spacing: 21
            ) {
                ForEach(Array(viewModel.works.enumerated()), id: \.element.id) { index, work in
                    NavigationLink {
                        WorkDetailView(
                            viewModel: WorkDetailViewModel(apiClient: apiClient, workID: work.id),
                            apiClient: apiClient,
                            downloadRepository: downloadRepository
                        )
                    } label: {
                        WMLibraryCard(work: work, apiClient: apiClient, focused: keyIndex.map { $0 == index } ?? (focusedWork.map { $0 == work.id } ?? phoneGridFocused(index: index)), cover: viewModel.viewMode == .cover)
                    }
                    .id(work.id)
                    .parityButtonStyle(.plain)
                    .accessibilityLabel("Open \(work.title)")
                    .accessibilityAddTraits(.isLink)
                    .focusable()
                    .focused($focusedWork, equals: work.id)
                    .focusEffectDisabled()
                    .simultaneousGesture(LongPressGesture(minimumDuration: 0.5).onEnded { _ in actionsWork = work })
                    .task {
                        if work.id == viewModel.works.last?.id { await viewModel.loadMore() }
                    }
                }
            }
            .padding(.horizontal, 16)
            .padding(.top, 84 + WM.topShift)
            .padding(.bottom, 130)
        }
        .focusable()
        .focused($gridKeys)
        .focusEffectDisabled()
        .onAppear { gridKeys = true }
        .onKeyPress(phases: [.down, .repeat]) { press in
            let count = viewModel.works.count
            guard count > 0 else { return .ignored }
            var at = keyIndex ?? 0
            switch press.key {
            case .rightArrow: at = min(count - 1, at + 1)
            case .leftArrow: at = max(0, at - 1)
            case .downArrow: at = min(count - 1, at + WMArtwork.columns)
            case .upArrow: at = max(0, at - WMArtwork.columns)
            default: return .ignored
            }
            keyIndex = at
            withAnimation(.easeInOut(duration: 0.2)) { reader.scrollTo(viewModel.works[at].id, anchor: .center) }
            return .handled
        }
        .scrollIndicators(.hidden)
        .refreshable { await viewModel.load() }
        .ignoresSafeArea(edges: .vertical)
        .webGutter()
        .keepInsideSafeArea()
        .webEdgeFade(.vertical, size: 38) // web scroll-edge fade, 38 pt on phones
        .task(id: viewModel.works.count) {
            #if DEBUG
            guard ParityLaunch.focus == "last", let last = viewModel.works.last else { return }
            // The grid pages in as it nears the end: wait for the last page to settle, then scroll to its last card.
            try? await Task.sleep(nanoseconds: 4_000_000_000)
            reader.scrollTo(last.id, anchor: UnitPoint(x: 0.5, y: 0.8)) // above the nav pill, so the ring is in frame
            #endif
        }
        }
    }

    private var stageLibraryContent: some View {
        GeometryReader { proxy in
            let phone = PlayarrLayout.isPhone(proxy.size)
            let panelWidth = phone ? proxy.size.width : proxy.size.width * 0.65
            let step = phone ? 0 : PlayarrArtworkPrefs.columnStep(artworkSize)
            let columnCount = viewModel.viewMode == .list ? 1 : max(1, (viewModel.viewMode == .cover ? (phone ? 3 : 5) : (phone ? 2 : 3)) + step)
            // Web tablet: the grid starts at 557 of 1366 pt and the three 229 pt columns end 85 pt before the panel edge.
            let viewportWidth = proxy.size.width
            let viewportHeight = proxy.size.height
            let gutter: CGFloat = phone ? 16 : max(28, viewportWidth * 0.058)
            let matchesWebScreenGrid = !phone && viewModel.viewMode == .screen
            let railInset: CGFloat = phone ? 16 : min(max(28, viewportWidth * 0.028), 54)
            let controlEdge = max(min(max(5, viewportWidth * 0.0065), 14), 0)
            let controlGap = min(max(18, viewportWidth * 0.015), 30)
            let trailing: CGFloat = phone ? 16 : matchesWebScreenGrid
                ? controlEdge + max(min(max(48, viewportWidth * 0.036), 62), 56) + controlGap
                : max(80, viewportWidth * 0.065)
            let gap: CGFloat = phone ? 12 : matchesWebScreenGrid
                ? min(max(14, viewportWidth * 0.0135), 28)
                : min(28, viewportWidth * 0.0135)
            let cardRail = viewportWidth * 0.62
            let cardWidth = phone
                ? (panelWidth - gutter - trailing - gap * CGFloat(columnCount - 1)) / CGFloat(columnCount)
                : matchesWebScreenGrid
                    ? (cardRail - railInset - trailing - gap * CGFloat(columnCount - 1)) / CGFloat(columnCount)
                    : (panelWidth - gutter - trailing - gap * CGFloat(columnCount - 1)) / CGFloat(columnCount)

            Group {
                if viewModel.viewMode == .coverFlow {
                    ScrollView(.horizontal) {
                        LazyHStack(spacing: -34) {
                            ForEach(Array(viewModel.works.enumerated()), id: \.element.id) { index, work in
                                NavigationLink {
                                    WorkDetailView(
                                        viewModel: WorkDetailViewModel(apiClient: apiClient, workID: work.id),
                                        apiClient: apiClient,
                                        downloadRepository: downloadRepository
                                    )
                                } label: {
                                    PlayarrArtwork(work: work, kind: .poster, apiClient: apiClient)
                                        .frame(width: phone ? 176 : 220, height: phone ? 264 : 330)
                                        .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
                                        .overlay(alignment: .bottomLeading) {
                                            Text(work.title)
                                                .font(.caption.weight(.bold)).foregroundStyle(.white)
                                                .lineLimit(2).padding(12)
                                                .frame(maxWidth: .infinity, alignment: .leading)
                                                .background(.black.opacity(0.48))
                                        }
                                        .rotation3DEffect(.degrees(index.isMultiple(of: 2) ? 7 : -7), axis: (x: 0, y: 1, z: 0))
                                        .shadow(color: .black.opacity(0.34), radius: 18, y: 10)
                                }
                                .parityButtonStyle(.plain)
                                .simultaneousGesture(LongPressGesture(minimumDuration: 0.5).onEnded { _ in actionsWork = work })
                                .task { if work.id == viewModel.works.last?.id { await viewModel.loadMore() } }
                            }
                        }
                        .scrollTargetLayout()
                        .padding(.horizontal, gutter + 24)
                    }
                    .contentMargins(.top, phone ? 112 : max(150, proxy.size.height * 0.19), for: .scrollContent)
                    .contentMargins(.bottom, phone ? 130 : 70, for: .scrollContent)
                    .scrollTargetBehavior(.viewAligned)
                } else {
                    ScrollViewReader { scrollProxy in
                    ScrollView(.vertical) {
                        LazyVGrid(
                    columns: Array(repeating: GridItem(.fixed(cardWidth), spacing: gap, alignment: .top), count: columnCount),
                    alignment: .leading,
                    spacing: phone ? 24 : matchesWebScreenGrid ? min(max(22, viewportHeight * 0.025), 36) : 27
                        ) {
                    ForEach(viewModel.playlists) { playlist in
                        NavigationLink {
                            PlaylistDetailView(playlist: playlist, apiClient: apiClient, downloadRepository: downloadRepository)
                        } label: {
                            playlistSearchCard(playlist, width: cardWidth)
                        }
                        .parityButtonStyle(.plain)
                    }
                    ForEach(viewModel.works) { work in
                        NavigationLink {
                            WorkDetailView(
                                viewModel: WorkDetailViewModel(apiClient: apiClient, workID: work.id),
                                apiClient: apiClient,
                                downloadRepository: downloadRepository
                            )
                        } label: {
                            if viewModel.viewMode == .list {
                                libraryListRow(work, width: cardWidth)
                            } else {
                                // A touch web page draws no focus ring, lift or scale on the first tile (owner 2026-10-19).
                                PlayarrMediaCard(
                                    work: work,
                                    apiClient: apiClient,
                                    width: cardWidth,
                                    showsSubtitle: false,
                                    focused: false,
                                    screenGridViewportWidth: matchesWebScreenGrid ? viewportWidth : nil
                                )
                                    .overlay(alignment: .topTrailing) {
                                        if !phone, let seen = progressedWorkIDs, !seen.contains(work.id) {
                                            WMUnseenDot().padding(.top, 7).padding(.trailing, 7)
                                        }
                                    }
                            }
                        }
                        .focusable(!phone)
                        .focused($focusedWork, equals: work.id)
                        .background {
                            GeometryReader { geometry in
                                Color.clear.preference(
                                    key: LibraryWorkFrameKey.self,
                                    value: [work.id: geometry.frame(in: .named("library-work-grid"))]
                                )
                            }
                        }
                        .parityButtonStyle(.plain)
                        .accessibilityLabel("Open \(work.title)")
                        .accessibilityAddTraits(.isLink)
                        .simultaneousGesture(LongPressGesture(minimumDuration: 0.5).onEnded { _ in actionsWork = work })
                        .task {
                            if work.id == viewModel.works.last?.id { await viewModel.loadMore() }
                        }
                    }
                    if viewModel.isLoadingMore { ProgressView().tint(PlayarrStyle.pink).frame(width: cardWidth, height: 80) }
                        }
                        .padding(.leading, gutter)
                        .padding(.trailing, trailing)
                        .padding(.top, phone ? 92 + WM.topShift : max(128, proxy.size.height * 0.15))
                        .padding(.bottom, phone ? 118 : max(48, proxy.size.height * 0.06))
                    }
                    .scrollClipDisabled() // the first tile's focus ring and glow are not cut at the grid edge
                    .webEdgeFade(.vertical, enabled: !phone)
                    .coordinateSpace(name: "library-work-grid")
                    .onPreferenceChange(LibraryWorkFrameKey.self) { frames in
                        guard !phone else { return }
                        visibleWorkID = LibraryViewModel.visibleWorkID(
                            works: viewModel.works,
                            frames: frames,
                            viewportHeight: viewportHeight
                        )
                    }
                    .overlay(alignment: .topTrailing) {
                        if !phone && !viewModel.isSearchMode && viewModel.sort == "title" && viewModel.viewMode != .list {
                            tabletAlphabetRail(scrollProxy, height: proxy.size.height - 263 - 24)
                                .padding(.trailing, 16).padding(.top, 263)
                        }
                    }
                    }
                }
            }
            .frame(width: panelWidth, height: proxy.size.height)
            .modifier(RailPaint(phone: phone, scheme: scheme))
            .offset(x: phone ? 0 : proxy.size.width * 0.35)
            .onDisappear {
                alphabetJumpTask?.cancel()
                alphabetJumpTask = nil
            }
            .refreshable { await viewModel.load() }
            .scrollIndicators(.hidden)
        }
    }

    private func previewCopy(_ work: Work, viewportWidth: CGFloat) -> some View {
        let year = WorkDetailView.tabletYearRangeLabel(releaseDate: work.releaseDate, endDate: work.endDate)
        let genres = work.genres.prefix(2).joined(separator: " · ")
        let metaItems = [year, genres.isEmpty ? nil : genres].compactMap { $0 }
        return VStack(alignment: .leading, spacing: 0) {
            WMText((work.genres.first ?? work.kind.displayName).uppercased(), 9.28, 860, color: WM.previewKicker, lh: 12, ls: 1.1)
                .padding(.bottom, 20)
            let isPad = UIDevice.current.userInterfaceIdiom == .pad
            let titleSize: CGFloat = isPad ? min(max(35.2, viewportWidth * 0.036), 80) : 42
            let titleWeight = isPad ? 560 : 400
            let titleFont = DesignFont.uiFont(
                family: "Nunito Sans", postScriptName: DesignFont.nunitoPostScriptName, size: titleSize, weight: titleWeight, fixedAxes: DesignFont.nunitoAxes
            )
            let nativeLineHeight = titleFont?.lineHeight ?? titleSize * 1.36
            let pitchCorrection = titleSize * 0.9 - nativeLineHeight
            let nineChWidth = titleFont.map { ("000000000" as NSString).size(withAttributes: [.font: $0]).width } ?? titleSize * 4.5
            let titleTracking = isPad ? -titleSize * 0.072 : -1.5
            let titleWidth = isPad ? min(viewportWidth * 0.24, nineChWidth) : 215
            let balancedLines = isPad ? titleFont.flatMap { BalancedTitleLayout.lines(for: work.title, font: $0, tracking: titleTracking, maxWidth: titleWidth) } : nil
            if isPad, let balancedLines {
                VStack(alignment: .leading, spacing: 0) {
                    ForEach(Array(balancedLines.enumerated()), id: \.offset) { _, line in
                        Text(line)
                            .font(WM.font(titleSize, titleWeight))
                            .tracking(titleTracking)
                            .foregroundStyle(PlayarrStyle.ink)
                            .parityRenderedText(line, role: "heading", size: titleSize, weight: titleWeight, color: PlayarrStyle.ink)
                            .lineLimit(1)
                            .fixedSize(horizontal: false, vertical: true)
                            .frame(height: titleSize * 0.9, alignment: .top)
                    }
                }
                .accessibilityElement(children: .ignore)
                .accessibilityLabel(work.title)
                .accessibilityAddTraits(.isHeader)
            } else {
                Text(work.title)
                    .font(WM.font(titleSize, titleWeight))
                    .tracking(titleTracking)
                    .lineSpacing(pitchCorrection)
                    .foregroundStyle(PlayarrStyle.ink)
                    .parityRenderedText(work.title, role: "heading", size: titleSize, weight: titleWeight, color: PlayarrStyle.ink)
                    .lineLimit(isPad ? nil : 3)
                    .frame(width: isPad ? titleWidth : nil, alignment: .leading)
                    .frame(maxWidth: isPad ? nil : 215, alignment: .leading)
                    .fixedSize(horizontal: false, vertical: isPad)
                    .padding(.bottom, pitchCorrection)
                    .accessibilityAddTraits(.isHeader)
            }
            HStack(spacing: 12.8) {
                ForEach(metaItems, id: \.self) { WMText($0, 9.92, 600, color: WM.previewInk, lh: 14) }
            }
            .padding(.top, 26)
            if let overview = work.overview {
                let overviewSize: CGFloat = isPad ? min(max(16 * 0.64, viewportWidth * 0.0072), 16 * 0.92) : 11.5
                let overviewFont = isPad
                    ? DesignFont.uiFont(
                        family: "Nunito Sans",
                        postScriptName: DesignFont.nunitoPostScriptName,
                        size: overviewSize,
                        weight: 600,
                        fixedAxes: DesignFont.nunitoAxes
                    )
                    : nil
                let overviewWidth = isPad
                    ? (overviewFont.map { (String(repeating: "0", count: 42) as NSString).size(withAttributes: [.font: $0]).width } ?? overviewSize * 23.5)
                    : 0
                let overviewLineHeight = overviewFont?.lineHeight ?? overviewSize * 1.36
                Text(overview)
                    .font(isPad ? WM.font(overviewSize, 600) : WM.font(11.5, 500))
                    .foregroundStyle(isPad ? WM.previewInk : PlayarrStyle.inkSoft)
                    .lineSpacing(isPad ? max(0, overviewSize * 1.58 - overviewLineHeight) : 2.5)
                    .parityRenderedText(overview, role: "text", size: isPad ? overviewSize : 11.5, weight: isPad ? 600 : 500, color: isPad ? WM.previewInk : PlayarrStyle.inkSoft)
                    .lineLimit(5)
                    .frame(maxWidth: isPad ? overviewWidth : nil, alignment: .leading)
                    .padding(.top, 20)
            }
        }
    }

    /// Web tablet page header (measured at 1366 pt): back circle at x 122, title at x 182, "N TITLES" below, and the
    /// Filters button (icon over its label) at the right edge.
    private func tabletHeader(proxy: GeometryProxy) -> some View {
        let scale = proxy.size.width / 1366
        return ZStack(alignment: .topLeading) {
            PlayarrBackButton(action: goHome).offset(x: 120.84 * scale, y: 53.23 * scale)
            WMTitleWithDetail(
                detail: viewModel.total.map { "\($0.formatted(.number.grouping(.automatic))) \(viewModel.selectedKind == .artist ? "artists" : "titles")" },
                maxWidth: max(0, (proxy.size.width > 1100 ? proxy.size.width * 0.24 : proxy.size.width * 0.6) - 181.23 * scale - 4), size: 9.92, gap: 15
            ) {
                WMText(title, 23.91 * scale, 580, lh: 32, ls: -1, role: "heading")
            }
            .offset(x: 181.23 * scale, y: 59.23 * scale)
            HStack {
                Spacer()
                PlayarrHeaderPill(label: "Filters", systemImage: "slider.horizontal.3") { showingFilters = true }
            }
            .padding(.trailing, 16 * scale).offset(y: min(max(116, proxy.size.height * 0.14), 164))
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
    }

    private func pageHeading(phone: Bool, proxy: GeometryProxy) -> some View {
        HStack(spacing: phone ? 10 : 15) {
            Text(title)
                .font(.custom("Avenir Next", fixedSize: phone ? 22 : min(34, proxy.size.width * 0.0175)).weight(.medium))
                .tracking(phone ? -1 : -1.5)
                .foregroundStyle(PlayarrStyle.ink)
                .lineLimit(1)
            if !phone, let total = viewModel.total {
                WMHeaderDetail(text: "\(total) titles", gap: 14)
            }

            Spacer()

            if title == "Search" {
                HStack(spacing: 8) {
                    Image(systemName: "magnifyingglass")
                    TextField("Search your library", text: $viewModel.searchText)
                        .focused($searchFocused)
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled()
                        .submitLabel(.search)
                        .onSubmit { Task { await viewModel.load() } }
                        .onChange(of: viewModel.searchText) { _, value in
                            if value.isEmpty { Task { await viewModel.load() } }
                        }
                }
                .font(.custom("Avenir Next", fixedSize: 12))
                .foregroundStyle(PlayarrStyle.inkSoft)
                .padding(.horizontal, 12)
                .frame(width: phone ? 150 : 220, height: phone ? 42 : 44)
                .background(PlayarrStyle.surfaceStrong.opacity(0.72))
                .overlay { Rectangle().stroke(PlayarrStyle.lineStrong, lineWidth: 1) }
                Menu {
                    ForEach(LibraryViewModel.SearchScope.allCases, id: \.self) { scope in
                        Button {
                            viewModel.searchScope = scope
                            Task { await viewModel.load() }
                        } label: {
                            if scope == viewModel.searchScope { Label(searchScopeLabel(scope), systemImage: "checkmark") }
                            else { Text(searchScopeLabel(scope)) }
                        }
                    }
                } label: {
                    Image(systemName: "line.3.horizontal.decrease.circle")
                        .frame(width: 42, height: 42)
                }
                .parityButtonStyle(.plain)
                .foregroundStyle(PlayarrStyle.inkSoft)
            } else {
                PlayarrHeaderPill(label: "Filters", systemImage: "slider.horizontal.3", iconOnly: phone) { showingFilters = true }
            }
        }
        .padding(.leading, phone ? 16 : max(102, proxy.size.width * 0.08))
        .padding(.trailing, phone ? 66 : max(22, proxy.size.width * 0.024))
        .padding(.top, phone ? max(56, WM.safeTop + 6) : min(66, max(34, proxy.size.height * 0.052)))
    }

    private func playlistSearchCard(_ playlist: Playlist, width: CGFloat) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            ZStack {
                RoundedRectangle(cornerRadius: 12, style: .continuous)
                    .fill(LinearGradient(colors: [PlayarrStyle.pink.opacity(0.3), PlayarrStyle.surfaceStrong], startPoint: .topLeading, endPoint: .bottomTrailing))
                Image(systemName: playlist.mediaType == .audio ? "music.note.list" : "play.rectangle")
                    .font(.system(size: min(44, width * 0.2), weight: .light)).foregroundStyle(PlayarrStyle.pink)
            }
            .frame(width: width, height: viewModel.viewMode == .list ? 96 : width * 1.42)
            Text(playlist.name).font(.subheadline.weight(.semibold)).foregroundStyle(PlayarrStyle.ink).lineLimit(1)
            Text("Playlist").font(.caption2.weight(.semibold)).foregroundStyle(PlayarrStyle.muted)
        }
    }

    private func searchScopeLabel(_ scope: LibraryViewModel.SearchScope) -> String {
        switch scope {
        case .all: "Everything"
        case .movie: "Movies"
        case .series: "Series"
        case .site: "Sites"
        case .artist: "Music"
        case .playlist: "Playlists"
        }
    }

    private func libraryListRow(_ work: Work, width: CGFloat) -> some View {
        HStack(spacing: 14) {
            PlayarrArtwork(work: work, kind: .poster, apiClient: apiClient)
                .frame(width: 62, height: 86)
                .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
            VStack(alignment: .leading, spacing: 5) {
                Text(work.title).font(.subheadline.weight(.semibold)).lineLimit(2)
                Text(work.genres.prefix(2).joined(separator: " · "))
                    .font(.caption2).foregroundStyle(PlayarrStyle.muted).lineLimit(1)
                Text(work.addedAt.formatted(date: .abbreviated, time: .omitted))
                    .font(.caption2).foregroundStyle(PlayarrStyle.muted)
            }
            Spacer()
            Image(systemName: "chevron.right").font(.caption.bold()).foregroundStyle(PlayarrStyle.muted)
        }
        .foregroundStyle(PlayarrStyle.ink)
        .frame(width: width)
        .frame(minHeight: 96)
        .padding(.horizontal, 12)
        .background(PlayarrStyle.surfaceStrong.opacity(0.62))
        .overlay { Rectangle().stroke(PlayarrStyle.line, lineWidth: 1) }
    }

    private var filterSheet: some View {
        NavigationStack {
            Form {
                Section("View") {
                    Picker("View", selection: $viewModel.viewMode) {
                        Label("List", systemImage: "list.bullet").tag(LibraryViewModel.ViewMode.list)
                        Label("Screen", systemImage: "rectangle.grid.2x2").tag(LibraryViewModel.ViewMode.screen)
                        Label("Covers", systemImage: "square.grid.3x3").tag(LibraryViewModel.ViewMode.cover)
                        if viewModel.selectedKind == .artist {
                            Label("Flow", systemImage: "rectangle.on.rectangle.angled").tag(LibraryViewModel.ViewMode.coverFlow)
                        }
                    }
                    .pickerStyle(.segmented)
                }
                Section("Sort") {
                    Picker("Sort by", selection: $viewModel.sort) {
                        Text("Title").tag("title")
                        Text("Date added").tag("date_added")
                    }
                    Picker("Order", selection: $viewModel.order) {
                        Text(viewModel.sort == "title" ? "A–Z" : "Oldest first").tag("asc")
                        Text(viewModel.sort == "title" ? "Z–A" : "Newest first").tag("desc")
                    }
                    .pickerStyle(.segmented)
                }
            }
            .scrollContentBackground(.hidden)
            .background(PlayarrStyle.background)
            .navigationTitle("Library filters")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Done") {
                        showingFilters = false
                        Task { await viewModel.load() }
                    }
                }
            }
        }
        .presentationDetents([.medium])
    }

    private var emptyState: some View {
        VStack(spacing: 14) {
            Image(systemName: "sparkle.magnifyingglass")
                .font(.system(size: 38, weight: .light))
                .foregroundStyle(PlayarrStyle.pink)
            Text(viewModel.searchText.isEmpty ? "Nothing here yet" : "No results")
                .font(.custom("Avenir Next", fixedSize: 20).weight(.bold))
            if !viewModel.searchText.isEmpty {
                Text("Try another title, artist, genre, or tag.")
                    .font(.custom("Avenir Next", fixedSize: 12))
                    .foregroundStyle(PlayarrStyle.inkSoft)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .foregroundStyle(PlayarrStyle.ink)
    }
}

private struct LibraryWorkFrameKey: PreferenceKey {
    static var defaultValue: [UUID: CGRect] = [:]

    static func reduce(value: inout [UUID: CGRect], nextValue: () -> [UUID: CGRect]) {
        value.merge(nextValue(), uniquingKeysWith: { _, latest in latest })
    }
}

#Preview {
    let apiClient = PreviewAPIClient()
    NavigationStack {
        LibraryView(kind: .movie, apiClient: apiClient, downloadRepository: DownloadRepository(apiClient: apiClient))
    }
    .environmentObject(PlayarrLocalizationStore())
}

/// The alphabet rail's backing: opaque on a phone, a fade into the page on iPad. One stop list draws it and is recorded for the export.
private struct RailPaint: ViewModifier {
    let phone: Bool
    let scheme: ColorScheme

    private var stops: [Gradient.Stop] {
        if scheme == .dark {
            return [.init(color: .clear, location: 0), .init(color: PlayarrStyle.surface.opacity(0.92), location: 0.5), .init(color: PlayarrStyle.surface, location: 1)]
        }
        let frost = Color(red: 239.64 / 255, green: 238.2 / 255, blue: 238.68 / 255)
        return [
            .init(color: .clear, location: 0),
            .init(color: frost.opacity(0.68), location: 0.12),
            .init(color: frost.opacity(0.88), location: 0.34),
            .init(color: frost.opacity(0.96), location: 0.62),
            .init(color: frost, location: 1),
        ]
    }

    func body(content: Content) -> some View {
        if phone {
            content.background(PlayarrStyle.surface.opacity(0.96))
        } else {
            content
                .background(LinearGradient(stops: stops, startPoint: .leading, endPoint: .trailing))
                .parityGradient(stops, from: .leading, to: .trailing)
        }
    }
}
