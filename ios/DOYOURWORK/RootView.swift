import SwiftUI
import DoYourWorkCore

/// Decides how the app is laid out (docs/design/whiteboard-redesign.md).
///
/// - Narrow (an iPhone, or an iPad app squeezed into a slim window): the heading, then three pages
///   swiped between (family, feed, settings) with the tab bar floating at the bottom. Tapping a
///   family tile pushes that person's profile.
/// - Wide (an iPad, an unfolded iPhone Duo, laid out as a small tablet): the heading across the top,
///   then the family on the left as a pane; the right pane swipes between feed and settings, or
///   shows the profile of whoever was tapped.
/// - A foldable (the iPhone Duo), folded or open: either of those, but the heading and the tab bar
///   give way to `SideRail` down the trailing edge, so the pages get the full height.
struct RootView: View {
    @EnvironmentObject var store: AppStore
    @EnvironmentObject var fb: Feedback
    @Environment(\.horizontalSizeClass) private var sizeClass
    @Environment(\.scenePhase) private var scenePhase

    // Kept in the scene, not the view: changing the theme or the appearance redraws the whole app,
    // and that shouldn't throw you back to the family page.
    @SceneStorage("page") private var page = Page.family
    /// Whose profile is open, if anyone's.
    @SceneStorage("profile") private var profileId = ""
    /// Whose photo and border settings shows: picked there, or from a profile. Empty falls back to
    /// whose phone this is.
    @SceneStorage("person") private var personId = ""
    /// "Switch person" was tapped in settings: ask whose profile, even on a phone that's someone's.
    @SceneStorage("choosing") private var choosing = false
    /// On the iPhone Duo, folded or open: its status column, where `SideRail` goes.
    @State private var column: StatusColumn?
    /// UI tests ask for the rail on a phone without a status column, where it takes a column of its own.
    private let forcedRail = AppStore.launchArguments.contains("-sideRail")
    /// The tabs move into `SideRail` down the side.
    private var foldable: Bool { column != nil || forcedRail }
    /// The rail in a column of its own, beside the pages.
    private var ownRail: Bool { foldable && column == nil }

    /// The rail's tabs: picking one closes any open profile and goes to that page.
    private func railSelection(_ pages: [Page]) -> Binding<Page> {
        Binding(get: { pages.contains(page) ? page : pages[0] },
                set: { profileId = ""; page = $0 })
    }

    /// The person settings shows, if there is one.
    private var person: Player? {
        guard !choosing else { return nil }
        let id = personId.isEmpty ? store.me : personId
        return store.players.first { $0.id == id }
    }

    private var profile: Player? { store.players.first { $0.id == profileId } }

    /// Dares need each phone to be someone's: only a family on more than one phone has them.
    private var canDare: Bool { store.isLinked && store.me.map { id in store.players.contains { $0.id == id } } == true }

    /// Once per launch: a UI test starting from nothing shouldn't find the last run's page or profile
    /// still open (the scene keeps them across launches).
    private static var testResetDone = false

    var body: some View {
        layout
            .background(StatusColumnReader { column = $0 })
            .onAppear {
                if AppStore.uiTesting && AppStore.launchArguments.contains("-resetData") && !Self.testResetDone {
                    Self.testResetDone = true; reset()
                }
            }
            // Sync on open and every 10 seconds while the app is on screen, as on Android.
            .task { while !Task.isCancelled { store.requestSync(); try? await Task.sleep(for: .seconds(10)) } }
            // The two daily notifications: asked about once the family is set up, and rescheduled
            // whenever the app opens or leaves the screen (a new day, a new player, a new phone owner).
            .onChange(of: scenePhase, initial: true) { _, _ in remind() }
            .onChange(of: store.isSetUp) { _, _ in remind() }
            .onChange(of: store.me) { _, _ in remind() }
    }

    @ViewBuilder private var layout: some View {
        // A phone that just joined a family: until its lists have loaded once, no players doesn't
        // mean a new family.
        if store.isLinked && !store.hasSynced && !store.isSetUp { FamilyLoadingView() }
        else if !store.isSetUp { SetupView().onAppear(perform: reset) }
        else if sizeClass == .regular { twoPane } else { onePane }
    }

    private func remind() {
        if store.isSetUp && scenePhase == .active { ReminderScheduler.shared.askPermission(store) }
        ReminderScheduler.shared.reschedule(store, force: true)
    }

    /// The scoreboard was erased and set up again: start from the family page.
    private func reset() {
        page = .family; profileId = ""; personId = ""; choosing = false
    }

    private func choose(_ p: Player) { personId = p.id; choosing = false }

    /// From a profile to that person's photo and border, in settings.
    private func editLook(_ p: Player) {
        personId = p.id; choosing = false; profileId = ""
        withAnimation(.easeInOut(duration: 0.25)) { page = .settings }
    }

    @ViewBuilder private func content(_ p: Page) -> some View {
        switch p {
        case .family: FamilyPage(onPick: { profileId = $0.id })
        case .feed: FeedPage()
        case .settings: SettingsPage(person: person, onChoose: choose, onSwitch: { choosing = true })
        }
    }

    /// Someone's profile, with the ways out of it.
    private func profileView(_ p: Player) -> some View {
        // On your own phone, your own look; on a shared one, anyone's.
        let mine = !store.isLinked || store.me == nil || store.me == p.id
        return PlayerView(player: p,
                          onBack: { profileId = "" },
                          canDare: canDare && store.me != p.id,
                          onEditLook: mine ? { editLook(p) } : nil)
            // A fresh screen per person, so one kid's half-picked card doesn't carry over to the next.
            .id(p.id)
    }

    // MARK: One screen

    private var onePane: some View {
        HStack(spacing: 0) {
            stack
            // Beside the stack, so it stays put while a profile is open over the pages.
            if ownRail { SideRail(pages: Page.allCases, selection: railSelection(Page.allCases)) }
        }
        .overlay(alignment: .topTrailing) {
            if let column { SideRail(pages: Page.allCases, selection: railSelection(Page.allCases), column: column) }
        }
        .background(AppBackdrop())
    }

    private var stack: some View {
        NavigationStack(path: Binding(
            get: { profile.map { [$0.id] } ?? [] },
            set: { profileId = $0.last ?? "" }
        )) {
            VStack(spacing: 0) {
                if !foldable { LogoHeading() }
                PagesView(pages: Page.allCases, selection: $page, showsBar: !foldable) { content($0) }
            }
            .background(AppBackdrop())
            .toolbar(.hidden, for: .navigationBar)
            .navigationDestination(for: String.self) { id in
                if let p = store.players.first(where: { $0.id == id }) {
                    profileView(p).background(AppBackdrop()).toolbar(.hidden, for: .navigationBar)
                }
            }
        }
    }

    // MARK: Two panes

    private var twoPane: some View {
        GeometryReader { geo in
            let listWidth = Self.listWidth(geo)
            let right: [Page] = [.feed, .settings]
            // The heading runs across both panes, so the family and what's beside it start at the
            // same height.
            VStack(spacing: 0) {
            if !foldable { LogoHeading() }
            HStack(spacing: 0) {
                FamilyPage(selectedId: profile?.id, onPick: { profileId = $0.id })
                    .frame(width: listWidth)
                Divider()
                Group {
                    if let profile { profileView(profile) }
                    else {
                        PagesView(pages: right, selection: Binding(get: { right.contains(page) ? page : .feed }, set: { page = $0 }), showsBar: !foldable) { content($0) }
                    }
                }
                // Rows stretched across a 13-inch screen are hard to read, so the pages keep to a
                // column of at most 640 points.
                .safeAreaPadding(.horizontal, Self.columnInset(paneWidth: geo.size.width - listWidth - 1 - (ownRail ? SideRail.width : 0)))
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                if ownRail { SideRail(pages: right, selection: railSelection(right)) }
            }
            }
            .overlay(alignment: .topTrailing) {
                if let column { SideRail(pages: right, selection: railSelection(right), column: column) }
            }
        }
        .background(AppBackdrop())
    }

    /// How far in from each side of the right-hand pane its words sit, so they read as a column
    /// of at most 640 points.
    static func columnInset(paneWidth: CGFloat) -> CGFloat { max(0, (paneWidth - 640) / 2) }

    /// How wide the family pane is beside the pages. Roughly a third of the width, kept between
    /// limits so it's neither cramped on an upright iPad nor sprawling on a big one turned sideways.
    /// An unfolded iPhone Duo is laid out as a small tablet like any other, not split at its fold.
    static func listWidth(_ geo: GeometryProxy) -> CGFloat { min(max(geo.size.width * 0.36, 320), 420) }
}

/// A phone that just joined a family: waiting for the family's players to load.
private struct FamilyLoadingView: View {
    @EnvironmentObject var store: AppStore

    var body: some View {
        VStack(spacing: 16) {
            Text("DOYOURWORK").font(.app(fixedSize: 34, weight: .black)).lineLimit(1).minimumScaleFactor(0.6).foregroundStyle(Palette.heat.stops[0])
            if store.syncStatus == "offline" {
                Text("Can't reach the family's scoreboard. Check the connection and try again.").foregroundStyle(.secondary).multilineTextAlignment(.center)
                Button("Try again") { store.requestSync() }.buttonStyle(.bordered)
            } else {
                ProgressView()
                Text("Loading the family…").foregroundStyle(.secondary)
            }
        }
        .padding(24)
    }
}
