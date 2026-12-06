import SwiftUI
import DoYourWorkCore

/// The pages the app swipes between (docs/design/whiteboard-redesign.md). A person's day opens
/// from their family tile, over these.
enum Page: String, CaseIterable, Identifiable {
    case family, feed, settings
    var id: String { rawValue }
    var icon: String {
        switch self {
        case .family: "person.3.fill"
        case .feed: "list.bullet.rectangle.fill"
        case .settings: "gearshape.fill"
        }
    }
}

/// Pages side by side, swiped between, with the tab bar floating over the bottom. With
/// `showsBar` off (a foldable, where `SideRail` holds the tabs) the pages run the full height.
struct PagesView<Content: View>: View {
    let pages: [Page]
    @Binding var selection: Page
    var showsBar = true
    @ViewBuilder let content: (Page) -> Content

    var body: some View {
        TabView(selection: $selection) {
            ForEach(pages) { page in
                // Room at the bottom so the last tile can scroll out from under the bar.
                content(page).safeAreaPadding(.bottom, showsBar ? 76 : 0).tag(page)
            }
        }
        .tabViewStyle(.page(indexDisplayMode: .never))
        .overlay(alignment: .bottom) {
            if showsBar { TabBar(pages: pages, selection: $selection).padding(.bottom, 4) }
        }
    }
}

/// On a foldable, folded or open: a slim column down the trailing edge holding what would
/// otherwise sit across the top and bottom, the app's mark and the tabs, so the pages get the full
/// height. On the iPhone Duo it goes in the column iOS keeps down the right for the clock and
/// status icons, under them, so it takes no room from the pages; elsewhere (`-sideRail` in UI
/// tests) it's a column of its own.
struct SideRail: View {
    let pages: [Page]
    @Binding var selection: Page
    var column: StatusColumn? = nil

    var body: some View {
        if let column {
            rail(markTop: 8)
                .frame(width: column.width)
                .padding(.top, column.top)
                .frame(maxHeight: .infinity, alignment: .top)
                .ignoresSafeArea(.container, edges: .trailing)
        } else {
            rail(markTop: 12).frame(width: SideRail.width)
        }
    }

    private func rail(markTop: CGFloat) -> some View {
        VStack(spacing: 0) {
            Image("DYWMark").resizable().scaledToFit().frame(width: 44)
                .padding(.top, markTop)
                .accessibilityLabel("DOYOURWORK").accessibilityAddTraits(.isHeader)
            Spacer(minLength: 12)
            TabBar(pages: pages, selection: $selection, vertical: true).padding(.bottom, 8)
        }
    }

    /// The width of the rail's own column, where iOS has none.
    static let width: CGFloat = 76
}

/// The iPhone Duo's status column: as wide as the right safe-area inset, with the clock and status
/// icons in its top `top` points.
struct StatusColumn: Equatable {
    var width: CGFloat
    var top: CGFloat
}

/// Reports the status column on a device with a hinge (the iPhone Duo), folded or open, and nil
/// anywhere else. Before iOS 27.1 there's no way to ask, and no foldable iPhone either.
struct StatusColumnReader: UIViewRepresentable {
    let onChange: (StatusColumn?) -> Void

    func makeUIView(context: Context) -> Probe {
        let view = Probe()
        view.onChange = onChange
        view.isUserInteractionEnabled = false
        // The iOS 27.1 SDK came with Xcode 27.1 (Swift 6.4.1); CI's older Xcode builds without it.
        #if compiler(>=6.4.1)
        if #available(iOS 27.1, *) {
            view.addInteraction(UIHingeInteraction { [weak view] _, update in
                view?.hasHinge = update.hinge != nil
                view?.report()
            })
        }
        #endif
        return view
    }

    func updateUIView(_ uiView: Probe, context: Context) { uiView.onChange = onChange }

    final class Probe: UIView {
        var onChange: (StatusColumn?) -> Void = { _ in }
        var hasHinge = false
        private var last: StatusColumn??

        override func layoutSubviews() { super.layoutSubviews(); report() }
        override func safeAreaInsetsDidChange() { super.safeAreaInsetsDidChange(); report() }

        func report() {
            var column: StatusColumn?
            #if compiler(>=6.4.1)
            if #available(iOS 27.1, *), hasHinge, let window, window.safeAreaInsets.right > 0 {
                let edge = window.bounds.maxX - 1
                // The clock and status icons: what iOS reserves against the right edge.
                let top = window.reservedRegions(kind: .occlusion)
                    .filter { $0.frame.maxX >= edge }
                    .map(\.frame.maxY).max() ?? 0
                column = StatusColumn(width: window.safeAreaInsets.right, top: top)
            }
            #endif
            guard last != .some(column) else { return }
            last = .some(column)
            let onChange = onChange
            DispatchQueue.main.async { onChange(column) }
        }
    }
}

/// The bar along the bottom, in the iOS 27 style: a floating pill holding the pages, the current
/// one on a darker bubble. Dares are made from someone's profile, not from here.
struct TabBar: View {
    @EnvironmentObject var fb: Feedback
    let pages: [Page]
    @Binding var selection: Page
    /// Stacked top to bottom, for `SideRail`.
    var vertical = false
    @Namespace private var bubble

    var body: some View {
        if vertical {
            VStack(spacing: 2) {
                ForEach(pages) { page in item(page) }
            }
            .padding(5)
            .barFill(Capsule())
        } else {
            HStack(spacing: 10) {
                HStack(spacing: 2) {
                    ForEach(pages) { page in item(page) }
                }
                .padding(5)
                .barFill(Capsule())
            }
            .padding(.horizontal, 16)
        }
    }

    private func item(_ page: Page) -> some View {
        let on = page == selection
        return Button {
            fb.tap(); withAnimation(.spring(duration: 0.3)) { selection = page }
        } label: {
            VStack(spacing: 2) {
                Image(systemName: page.icon).font(.system(size: 17, weight: .semibold))
                Text(page.rawValue.prefix(1).uppercased() + page.rawValue.dropFirst()).font(.app(fixedSize: 11, weight: .semibold))
            }
            .foregroundStyle(on ? Palette.heat.stops[0] : Color.appText.opacity(0.85))
            .frame(width: vertical ? 56 : 72, height: vertical ? 56 : 48)
            .background {
                if on { Capsule().fill(TabBar.bubbleColor).matchedGeometryEffect(id: "bubble", in: bubble) }
            }
            .contentShape(Capsule())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(page.rawValue)
        .accessibilityAddTraits(on ? .isSelected : [])
        .accessibilityIdentifier("page-\(page.rawValue)")
    }

    /// The selected page's bubble: darker than the bar, as iOS 27 does it.
    static var bubbleColor: Color {
        let s = ThemeStore.shared
        switch s.appearance {
        case .dark: return Color.appBackground
        case .light: return Color.hex(0xE6E6EB)
        case .glass: return Color.black.opacity(0.28)
        }
    }
}

private extension View {
    /// The bar's own fill: lighter than the page in dark, white in light, frosted in glass.
    @ViewBuilder func barFill<S: Shape>(_ shape: S) -> some View {
        let s = ThemeStore.shared
        switch s.appearance {
        case .glass:
            self.background(.ultraThinMaterial, in: shape).overlay(shape.stroke(Color.white.opacity(0.22), lineWidth: 0.75))
                .shadow(color: .black.opacity(0.25), radius: 12, y: 4)
        case .light:
            self.background(Color.white, in: shape).shadow(color: .black.opacity(0.12), radius: 12, y: 4)
        case .dark:
            self.background(Color.mix(s.current.bg, s.current.text, 0.16), in: shape)
                .overlay(shape.stroke(Color.white.opacity(0.06), lineWidth: 0.75))
                .shadow(color: .black.opacity(0.4), radius: 12, y: 4)
        }
    }
}

/// A rounded card on the background: the redesign's building block for anything grouped.
struct GroupCard<Content: View>: View {
    var padding: CGFloat = 16
    @ViewBuilder let content: Content
    var body: some View {
        VStack(alignment: .leading, spacing: 10) { content }
            .padding(padding)
            .frame(maxWidth: .infinity, alignment: .leading)
            .panel(RoundedRectangle(cornerRadius: 22, style: .continuous))
    }
}

// MARK: - family

/// Everyone who does chores, as photo tiles. Tapping one opens their chores. The last tile adds
/// someone (admin).
struct FamilyPage: View {
    @EnvironmentObject var store: AppStore
    @EnvironmentObject var fb: Feedback
    @EnvironmentObject var gate: AdminGate
    @State private var adding = false
    /// Highlighted on a wide screen, where their day is open beside this.
    var selectedId: String?
    let onPick: (Player) -> Void

    var body: some View {
        GeometryReader { geo in
            // As big as the page allows: one person fills it, and the tiles shrink as more join
            // (`FamilyGrid`), leaving room below for "whose phone" on a linked phone.
            // The "whose phone" card (a title and a row of names) is far taller than the line that
            // follows once it's answered; leave room for whichever shows, or on a small phone the
            // card goes under the tiles where the page doesn't scroll.
            let asking = store.isLinked && !store.players.isEmpty
                && !store.members.contains(where: { $0.id == store.me })
            let below: CGFloat = asking ? 128 : store.isLinked ? 32 : 0
            // Room for "Add a person" after everyone.
            let layout = FamilyGrid.layout(count: store.players.count + 1, width: Double(geo.size.width - 32),
                                           height: Double(geo.size.height - 16 - below))
            ScrollView {
                VStack(alignment: .leading, spacing: 12) {
                    if store.players.isEmpty {
                        Text("Nobody's here yet. Add someone to get started.")
                            .font(.app(.callout)).foregroundStyle(Color.done)
                    }
                    LazyVGrid(columns: Array(repeating: GridItem(.fixed(layout.tileWidth), spacing: FamilyGrid.gap), count: layout.columns),
                              spacing: FamilyGrid.gap) {
                        ForEach(store.players) { p in tile(p, layout) }
                        addTile(layout)
                    }
                    if store.isLinked { WhosePhone() }
                }
                .padding(.horizontal, 16).padding(.top, 8).padding(.bottom, 8)
            }
            .scrollDisabled(!layout.scrolls)
            .scrollBounceBehavior(.basedOnSize)
        }
        .sheet(isPresented: $adding) { MemberEditor(member: nil).appChrome(store, fb) }
    }

    /// "Add a person": the same shape as everyone's tile, a plus where the face would be.
    private func addTile(_ layout: FamilyGrid.Layout) -> some View {
        let a = CGFloat(layout.avatar)
        let scale = min(1.8, max(1, a / 110))
        return Button { fb.tap(); gate.requireAdmin { adding = true } } label: {
            VStack(spacing: 6 * scale) {
                Image(systemName: "plus").font(.system(size: max(28, a * 0.3), weight: .bold)).foregroundStyle(Color.done)
                    .frame(width: a * 0.6, height: a * 0.6)
                    .background(Color.appBackground.opacity(ThemeStore.shared.isGlass ? 0.35 : 1), in: Circle())
                Text("Add a person").font(.app(fixedSize: 15 * scale, weight: .bold)).foregroundStyle(Color.done)
                    .lineLimit(1).minimumScaleFactor(0.6)
            }
            .padding(.horizontal, 6)
            .frame(width: layout.tileWidth, height: layout.tileHeight)
            .panel(RoundedRectangle(cornerRadius: 18, style: .continuous))
            .contentShape(RoundedRectangle(cornerRadius: 18, style: .continuous))
        }
        .buttonStyle(BandPress())
        .accessibilityLabel("Add a person")
        .accessibilityIdentifier("add-person")
    }

    private func tile(_ p: Player, _ layout: FamilyGrid.Layout) -> some View {
        let streak = store.streak(p.id)
        // Sent in and not looked at yet, over the feed's week (where the earlier ones are approved),
        // so an admin can see who has something waiting. As on Android.
        let since = store.calendar.date(byAdding: .day, value: -6, to: store.calendar.startOfDay(for: Date()))!
        let waiting = store.logs.filter { $0.playerId == p.id && $0.status == Status.pending && $0.timestamp >= since }.count
        let on = p.id == selectedId
        let a = CGFloat(layout.avatar)
        // The name and streak grow with the tile, within limits.
        let scale = min(1.8, max(1, a / 110))
        return Button { fb.tap(); onPick(p) } label: {
            VStack(spacing: 2 * scale) {
                AvatarView(player: p, size: a)
                Text(store.shownName(p)).font(.app(fixedSize: 15 * scale, weight: .bold)).foregroundStyle(Color.appText)
                    .lineLimit(1).minimumScaleFactor(0.6)
                StreakBadge(streak: streak).scaleEffect(scale).frame(height: 18 * scale)
                if waiting > 0 {
                    Text("\(waiting) waiting").font(.app(fixedSize: 12 * min(scale, 1.4), weight: .bold)).foregroundStyle(Palette.heat.ink)
                        .padding(.horizontal, 8).padding(.vertical, 2).background(Palette.heat.stops[0], in: Capsule())
                        .lineLimit(1)
                }
            }
            .padding(.horizontal, 6)
            .frame(width: layout.tileWidth, height: layout.tileHeight)
            .panel(RoundedRectangle(cornerRadius: 18, style: .continuous))
            .overlay { if on { RoundedRectangle(cornerRadius: 18, style: .continuous).strokeBorder(Palette.heat.stops[0], lineWidth: 3) } }
            .contentShape(RoundedRectangle(cornerRadius: 18, style: .continuous))
        }
        .buttonStyle(BandPress())
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(store.shownName(p)), \(streak)-day streak" + (waiting > 0 ? ", \(waiting) waiting" : ""))
        .accessibilityAddTraits(on ? [.isButton, .isSelected] : .isButton)
        .accessibilityIdentifier("tile-\(p.id)")
    }
}

/// Pressing a tile dims it a touch and settles it back.
struct BandPress: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .brightness(configuration.isPressed ? -0.08 : 0)
            .scaleEffect(configuration.isPressed ? 0.97 : 1)
            .animation(.easeOut(duration: 0.15), value: configuration.isPressed)
    }
}

/// A linked phone: whose phone it is, asked once.
private struct WhosePhone: View {
    @EnvironmentObject var store: AppStore
    @EnvironmentObject var fb: Feedback

    var body: some View {
        if let me = store.me, let mine = store.members.first(where: { $0.id == me }) {
            Text("This is \(store.shownName(mine))'s phone.").font(.app(.caption)).foregroundStyle(Color.done)
                .frame(maxWidth: .infinity)
        } else if !store.players.isEmpty {
            GroupCard {
                Text("Whose phone is this?").font(.app(.headline)).foregroundStyle(Color.appText)
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 8) {
                        ForEach(store.players) { p in
                            Button(store.shownName(p)) { fb.tap(); store.setMe(p) }
                                .font(.app(.callout)).fontWeight(.bold).foregroundStyle(Color.appText)
                                .padding(.horizontal, 18).frame(minHeight: 44).background(Color.appBackground, in: Capsule())
                        }
                    }
                }
            }
        }
    }
}

// MARK: - feed

/// What everyone's done this week, newest first, with the dares among it on a linked phone.
struct FeedPage: View {
    @EnvironmentObject var store: AppStore
    @EnvironmentObject var fb: Feedback

    /// One line of the feed: a dare, a chore someone's doing today, or a chore sent.
    private enum Entry: Identifiable {
        case dare(Dare)
        case doing(playerId: String, choreId: String, checked: Bool)
        case done(ChoreLog)
        var id: String {
            switch self {
            case .dare(let d): "dare|\(d.from)|\(d.target)|\(d.choreId)|\(d.day)"
            case .doing(let p, let c, _): "doing|\(p)|\(c)"
            case .done(let l): "done|\(l.id)"
            }
        }
    }

    var body: some View {
        let byId = Dictionary(store.members.map { ($0.id, $0) }, uniquingKeysWith: { a, _ in a })
        let cal = store.calendar
        let today = cal.startOfDay(for: Date())
        let since = cal.date(byAdding: .day, value: -6, to: today)!
        let done = Array(store.logs.filter { $0.timestamp >= since && byId[$0.playerId] != nil }
            .sorted { $0.timestamp > $1.timestamp }.prefix(100))
        // Earlier days' dares are out in the open; today's only to the one who made them.
        let dares: [Dare] = store.isLinked ? store.dares.filter { d in
            guard let day = Self.day(d.day, cal), day >= since, byId[d.from] != nil, byId[d.target] != nil else { return false }
            return d.day != store.todayKey || d.from == store.me
        } : []
        // Locked-in cards for today that haven't been sent: what people are doing right now.
        let doing: [Entry] = store.members.flatMap { p -> [Entry] in
            guard let c = store.cards["\(p.id)|\(store.todayKey)"], !c.submitted else { return [] }
            return c.choreIds.enumerated().map { i, id in .doing(playerId: p.id, choreId: id, checked: c.checked.indices.contains(i) && c.checked[i]) }
        }
        var days: [Date: [Entry]] = [:]
        for d in dares { if let day = Self.day(d.day, cal) { days[day, default: []].append(.dare(d)) } }
        if !doing.isEmpty { days[today, default: []] += doing }
        for l in done { days[cal.startOfDay(for: l.timestamp), default: []].append(.done(l)) }
        let sorted = days.sorted { $0.key > $1.key }
        return ScrollView {
            LazyVStack(alignment: .leading, spacing: 10) {
                if sorted.isEmpty {
                    Text("Nothing done yet this week. Chores show up here as they're sent in.")
                        .font(.app(.callout)).foregroundStyle(Color.done).padding(.top, 8)
                }
                ForEach(sorted, id: \.key) { day, entries in
                    Text(Self.dayName(day, cal)).font(.app(.subheadline)).fontWeight(.bold).foregroundStyle(Color.done).padding(.top, 8)
                    ForEach(entries) { e in entry(e, byId: byId, day: day) }
                }
            }
            .padding(.horizontal, 16).padding(.top, 8).padding(.bottom, 20)
        }
        .scrollBounceBehavior(.basedOnSize)
        .task(id: store.todayKey) { revealSound() }
    }

    /// The dare-landed sound, the first time the feed shows yesterday's dares that earned you points.
    private func revealSound() {
        guard store.isLinked, let me = store.me else { return }
        let yesterday = Engine.dayKey(store.calendar.date(byAdding: .day, value: -1, to: Date())!, calendar: store.calendar)
        let points = store.dares.filter { $0.day == yesterday }
            .reduce(0) { $0 + Engine.darePoints(playerId: me, $1, logs: store.logs, calendar: store.calendar) }
        if points > 0, store.firstReveal(yesterday) { fb.dareLanded() }
    }

    /// A sentence with the person's name in bold: "**Push** blew the leaves today."
    private func sentence(_ name: String, _ rest: String) -> Text {
        Text(name.prefix(1).uppercased() + name.dropFirst()).fontWeight(.bold) + Text(rest)
    }

    @ViewBuilder
    private func entry(_ e: Entry, byId: [String: Player], day: Date) -> some View {
        switch e {
        case .done(let l):
            if let p = byId[l.playerId] {
                let (word, color): (String, Color) = switch l.status {
                case Status.approved: ("approved", Theme.good)
                case Status.rejected: ("turned down", Theme.bad)
                default: ("waiting", Color.done)
                }
                let when = Phrase.when(l.timestamp, today: Date(), calendar: store.calendar)
                // Still waiting: Yes and No right on the row. The profile only has today, so this is
                // where an earlier day's waiting chores get looked at.
                row(p, sentence(store.shownName(p), " \(Phrase.did(store.choreName(l.choreId))) \(when)."), bolt: false,
                    waiting: l.status == Status.pending ? l : nil) {
                    // It was the chore of the day, worth double.
                    if l.choreOfDay { Image(systemName: "star.fill").foregroundStyle(Palette.heat.stops[0]).accessibilityLabel("chore of the day") }
                    Text(l.timestamp.formatted(date: .omitted, time: .shortened)).foregroundStyle(Color.done)
                    Text(word).foregroundStyle(color)
                }
            }
        case .doing(let pid, let cid, let checked):
            if let p = byId[pid] {
                row(p, sentence(store.shownName(p), " \(Phrase.doing(store.choreName(cid))) today."), bolt: false) {
                    Text(checked ? "checked off, not sent yet" : "on today's card").foregroundStyle(Color.done)
                }
            }
        case .dare(let d):
            if let from = byId[d.from], let target = byId[d.target] {
                let line = sentence(store.shownName(from), " dared ")
                    + Text(store.shownName(target)).fontWeight(.bold)
                    + Text(" to \(Phrase.toDo(store.choreName(d.choreId))).")
                row(from, line, bolt: true) {
                    if d.day == store.todayKey {
                        Text("secret until tomorrow").foregroundStyle(Color.done)
                    } else if Engine.dareLanded(d, logs: store.logs, calendar: store.calendar) {
                        Text("landed · +\(Engine.dareGuesserPoints) for \(store.shownName(from)), +\(Engine.dareDoerPoints) for \(store.shownName(target))")
                            .foregroundStyle(Theme.good)
                    } else {
                        Text("missed").foregroundStyle(Color.done)
                    }
                }
            }
        }
    }

    private func row<Detail: View>(_ p: Player, _ text: Text, bolt: Bool, waiting: ChoreLog? = nil, @ViewBuilder detail: () -> Detail) -> some View {
        HStack(spacing: 10) {
            HStack(spacing: 10) {
                AvatarView(player: p, size: 52, showsBorder: false).frame(width: 40, height: 40).offset(y: -4)
                VStack(alignment: .leading, spacing: 2) {
                    text.font(.app(.callout)).foregroundStyle(Color.appText).fixedSize(horizontal: false, vertical: true)
                    HStack(spacing: 6) {
                        if bolt { Image(systemName: "bolt.fill").foregroundStyle(Palette.heat.stops[0]) }
                        detail()
                    }
                    .font(.app(.footnote)).fontWeight(.semibold)
                }
                Spacer(minLength: 0)
            }
            // Read as one line, with the buttons beside it kept apart so they can be pressed.
            .accessibilityElement(children: .combine)
            if let waiting { ApproveButtons(log: waiting, ink: Color.appText, fill: Color.appBackground) }
        }
        .padding(.horizontal, 12).padding(.vertical, 10)
        .panel(RoundedRectangle(cornerRadius: 18, style: .continuous))
    }

    /// The start of the day a dare is for (its day is written yyyy-MM-dd).
    static func day(_ key: String, _ cal: Calendar) -> Date? {
        let parts = key.split(separator: "-").compactMap { Int($0) }
        guard parts.count == 3 else { return nil }
        return cal.date(from: DateComponents(year: parts[0], month: parts[1], day: parts[2]))
    }

    static func dayName(_ day: Date, _ cal: Calendar) -> String {
        if cal.isDateInToday(day) { return "Today" }
        if cal.isDateInYesterday(day) { return "Yesterday" }
        return day.formatted(.dateTime.weekday(.wide))
    }
}
