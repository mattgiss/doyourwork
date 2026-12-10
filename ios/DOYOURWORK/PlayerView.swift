import SwiftUI
import DoYourWorkCore

/// Someone's profile, opened from their family tile: their day (pick a card, check it off, submit,
/// then optionally a bonus round). "Dare" turns it into their chores to dare, in place; on your own
/// profile there's a way to change your look. "Edit" (admin) changes who they are, and a chore that's
/// waiting has its Yes and No right on its tile.
struct PlayerView: View {
    @EnvironmentObject var store: AppStore
    @EnvironmentObject var fb: Feedback
    @EnvironmentObject var gate: AdminGate
    let player: Player
    /// Back to the family. Nil where there's nothing to go back to.
    var onBack: (() -> Void)?
    /// Whether you can dare this person: not on an unlinked phone, or on your own profile.
    var canDare = false
    /// Change this person's photo and border, in settings. Nil on someone else's profile.
    var onEditLook: (() -> Void)?
    @State private var bonusPicking = false
    @State private var daring = false
    @State private var editingDisplayName = false
    @State private var displayNameDraft = ""
    @State private var editingMember = false
    @State private var showingHistory = false

    var body: some View {
        let card = store.card(for: player.id)
        let todays = store.todaysLogs(player.id)
        let statusToday = Engine.statusToday(todays)
        // Used up for today: awaiting an admin, approved, or on the card and not yet submitted.
        // A rejected chore isn't — it can be done again.
        // One chore, one person, per day: what the other players have in today.
        let others = store.takenByOthers(player.id)
        // Chores on a schedule that are due today go to the top of the picker, marked.
        let due = store.dueToday
        // Above those, starred: the chore of the day, worth double.
        let special = store.choreOfTheDay
        let tomorrow = store.dueTomorrow
        let taken = Engine.standingToday(statusToday).union((card?.choreIds ?? []).filter { statusToday[$0] == nil }).union(others.keys)
        // Picking (a day's card, or a bonus round): the chores to pick from. Its minutes and buttons
        // sit in the card at the top, the chores fill the rest.
        let picking: (pool: [EnrichedChore], bonus: Bool)? =
            daring && canDare ? nil
            : card == nil ? (Engine.choreOfDayFirst(Engine.dueFirst(store.pickable(player.id).filter { others[$0.id] == nil }, due: due), choreOfDay: special), false)
            : bonusPicking ? (Engine.choreOfDayFirst(Engine.dueFirst(store.pickable(player.id).filter { !taken.contains($0.id) }, due: due), choreOfDay: special), true)
            : nil
        VStack(spacing: 0) {
            // Who this is: their face, name and this week's points, then their version and streak,
            // on a rounded card of the theme's main colour.
            VStack(alignment: .leading, spacing: 10) {
                HStack(spacing: 10) {
                    // Leaving the bonus picker always needs a way back.
                    if bonusPicking || daring || onBack != nil {
                        Button { fb.tap(); if bonusPicking { bonusPicking = false } else if daring { daring = false } else { onBack?() } } label: {
                            Image(systemName: "chevron.left").font(.system(size: 18, weight: .bold)).frame(width: 32, height: 44)
                        }
                        .accessibilityLabel("Back").accessibilityIdentifier("back")
                    }
                    AvatarView(player: player, size: 64).frame(width: 52, height: 56).offset(y: -4)
                    VStack(alignment: .leading, spacing: 0) {
                        // Their own nickname, their own call: no admin needed, and it can't change the
                        // username their points are kept under.
                        // Picking a bonus round or daring, it says so, at full strength, and can't be renamed.
                        if bonusPicking || daring {
                            Text(bonusPicking ? "\(store.shownName(player)) · bonus" : "Dare \(store.shownName(player))")
                                .font(.app(.title3)).fontWeight(.black).lineLimit(1).minimumScaleFactor(0.6)
                                .accessibilityAddTraits(.isHeader)
                        } else {
                            Button {
                                fb.tap(); displayNameDraft = player.displayName ?? ""; editingDisplayName = true
                            } label: {
                                Text(store.shownName(player)).font(.app(.title3)).fontWeight(.black).lineLimit(1).minimumScaleFactor(0.6)
                            }
                            .buttonStyle(.plain)
                            .accessibilityHint("Changes your display name")
                        }
                        Text("\(store.rankLine(player.id)) · \(Phrase.count(store.weekPoints(player.id), "point")) this week").font(.app(.caption)).fontWeight(.semibold).opacity(0.85)
                            .lineLimit(1).minimumScaleFactor(0.7)
                    }
                    Spacer(minLength: 8)
                    if !bonusPicking && !daring {
                        if let onEditLook {
                            Button { fb.tap(); onEditLook() } label: {
                                Image(systemName: "camera.fill").font(.system(size: 15, weight: .bold)).frame(width: 40, height: 40)
                                    .background(Palette.heat.ink.opacity(0.18), in: Circle())
                            }
                            .accessibilityLabel("Photo and border").accessibilityIdentifier("edit-look")
                        }
                        if canDare {
                            Button { fb.tap(); daring = true } label: {
                                Text("Dare").font(.app(.footnote)).fontWeight(.bold)
                                    .padding(.horizontal, 2)
                                    .padding(.horizontal, 12).frame(height: 40)
                                    .background(Palette.heat.ink.opacity(0.18), in: Capsule())
                            }
                            .accessibilityLabel("Dare \(store.shownName(player))").accessibilityIdentifier("dare-person")
                        }
                        // On every profile, on every phone: admin is asked for when it's tapped.
                        Button { fb.tap(); gate.requireAdmin { editingMember = true } } label: {
                            Text("Edit").font(.app(.footnote)).fontWeight(.bold)
                                .padding(.horizontal, 2)
                                .padding(.horizontal, 12).frame(height: 40)
                                .background(Palette.heat.ink.opacity(0.18), in: Capsule())
                        }
                        .accessibilityLabel("Edit \(store.shownName(player))").accessibilityIdentifier("edit-person")
                    }
                }
                // Tapping the xp bar opens their history: rank, GOAT weeks and badges.
                Button { fb.tap(); showingHistory = true } label: {
                    CompactStats(rank: store.rank(player.id), streak: store.streak(player.id),
                                 goatWins: Rewards.goatWins(playerId: player.id, weeks: store.goatWeeks))
                }
                .buttonStyle(.plain)
                .accessibilityHint("Shows your rank, GOAT weeks and badges")
                .accessibilityIdentifier("history")
                if let picking {
                    PickerControls(playerId: player.id, pool: picking.pool, bonus: picking.bonus, due: due) { chosen in
                        if picking.bonus { store.logBonus(player, chosen); fb.submit(); bonusPicking = false }
                        else { store.lockIn(player, chosen); fb.lockIn() }
                    }
                }
            }
            .foregroundStyle(Palette.heat.ink).tint(Palette.heat.ink)
            .padding(.horizontal, 14).padding(.vertical, 8)
            .background(Palette.heat.stops[0], in: RoundedRectangle(cornerRadius: 22, style: .continuous))
            .padding(.horizontal, 16).padding(.top, 8).padding(.bottom, 4)

            if daring && canDare {
                DarePicker(target: player) { daring = false }
            } else if let card {
                if bonusPicking, let picking {
                    PickerView(playerId: player.id, pool: picking.pool, bonus: true, due: due, choreOfDay: special)
                } else {
                    CardRunView(player: player, card: card, todays: todays, others: others, tomorrow: tomorrow,
                                bonusLeft: store.pool(for: player.id).filter { !taken.contains($0.id) }.count) { bonusPicking = true }
                }
            } else {
                PickerView(playerId: player.id, pool: picking?.pool ?? [], bonus: false, due: due, choreOfDay: special, tomorrow: tomorrow,
                           notes: (store.rejectedToday(player.id) ? ["Today's earlier chores were turned down, so let's build a new card."] : [])
                               + (others.isEmpty ? [] : ["Someone else already has \(others.count == 1 ? "one" : "\(others.count)") of today's chores."]))
            }
        }
        .toolbar(.hidden, for: .navigationBar)
        .sheet(isPresented: $editingMember) { MemberEditor(member: player).appChrome(store, fb) }
        .sheet(isPresented: $showingHistory) { HistoryView(player: player).appChrome(store, fb) }
        .alert("Display name", isPresented: $editingDisplayName) {
            TextField("Anything you like", text: $displayNameDraft)
                .textInputAutocapitalization(.never).autocorrectionDisabled()
            Button("Save") { store.setDisplayName(player.id, displayNameDraft) }
            Button("Use my username", role: .destructive) { store.setDisplayName(player.id, "") }
            Button("Cancel", role: .cancel) {}
        } message: {
            Text("Shown in place of your username, \(player.name). Your chores and points stay exactly as they are. Up to \(DisplayName.maxLength) characters.")
        }
    }
}

/// The chores to pick from, two across. What's picked is kept in the store (`pickDrafts`), where
/// `PickerControls`, in the card at the top, adds them up and locks them in.
private struct PickerView: View {
    @EnvironmentObject var store: AppStore
    @EnvironmentObject var fb: Feedback
    let playerId: String
    let pool: [EnrichedChore]
    let bonus: Bool
    /// Chores due today, marked on their tiles.
    var due: Set<String> = []
    /// Today's chore of the day, starred on its tile.
    var choreOfDay: String? = nil
    /// Chores coming due tomorrow, listed under the tiles.
    var tomorrow: [Chore] = []
    /// Shown above the list when there's something the player should know before picking.
    var notes: [String] = []
    /// Half-picked cards live in the store, so they outlive this view being rebuilt (an iPad
    /// resized in split view, a foldable changing layout). As on Android (`pickDrafts`).
    private var draftKey: String { "\(playerId)|\(bonus)" }
    @State private var addingOwn = false
    private var picked: [String] {
        get { store.pickDrafts[draftKey] ?? [] }
        nonmutating set { store.pickDrafts[draftKey] = newValue }
    }

    var body: some View {
        let total = pool.filter { picked.contains($0.id) }.reduce(0) { $0 + $1.currentMinutes }
        let remaining = bonus ? Int.max : Engine.dailyMinutes - total
        ScrollView {
            LazyVStack(spacing: 0) {
                Text(bonus ? "Did a bit extra today? Pick what you did. Every chore still earns its points." : "Pick what you'd like to do today, then fill it up to \(Engine.dailyMinutes) minutes.")
                    .font(.app(.callout)).foregroundStyle(Color.done).frame(maxWidth: .infinity, alignment: .leading).padding(.horizontal, 20).padding(.vertical, 14)
                ForEach(notes, id: \.self) { note in
                    Text(note).font(.app(.footnote)).foregroundStyle(Theme.warn).frame(maxWidth: .infinity, alignment: .leading).padding(.horizontal, 20).padding(.bottom, 10)
                }
                LazyVGrid(columns: ChoreTile.columns, spacing: 10) {
                    ForEach(Array(pool.enumerated()), id: \.element.id) { i, c in
                        let isPicked = picked.contains(c.id)
                        ChoreTile(name: c.name, minutes: c.currentMinutes, escalLevel: c.escalLevel, checked: isPicked,
                                  index: i, count: pool.count, picking: true, due: due.contains(c.id),
                                  choreOfDay: c.id == choreOfDay) {
                            if isPicked { fb.tick(false); picked.removeAll { $0 == c.id } }
                            else if c.currentMinutes <= remaining { fb.tick(true); picked.append(c.id) }
                            else { fb.error() }
                        }
                    }
                }
                .padding(.horizontal, 16).padding(.bottom, 16)
                PillButton(label: "Add your own", systemImage: "plus") { fb.tap(); addingOwn = true }
                    .accessibilityIdentifier("add-own")
                    .padding(.horizontal, 16).padding(.bottom, 16)
                TomorrowStrip(chores: tomorrow)
            }
        }
        .scrollBounceBehavior(.basedOnSize)
        .sheet(isPresented: $addingOwn) {
            OwnChoreSheet(suggested: bonus ? 10 : min(max(remaining, ChoreIntake.minuteRange.lowerBound), 10)) { name, minutes in
                // Picked straight away when it fits; one already on the list that was picked stays picked.
                if let id = store.addOwnChore(playerId, name: name, minutes: minutes), !picked.contains(id),
                   bonus || minutes <= remaining { picked.append(id) }
                fb.tick(true)
            }
            .appChrome(store, fb)
        }
    }
}

/// A chore of the player's own: what it is and how long they'll spend on it. Only they see it in
/// their picker; an admin still says yes or no once it's done. As on Android (`OwnChoreDialog`).
private struct OwnChoreSheet: View {
    @EnvironmentObject var fb: Feedback
    @Environment(\.dismiss) private var dismiss
    let suggested: Int
    let onAdd: (String, Int) -> Void
    @State private var name = ""
    @State private var minutes = 10

    var body: some View {
        let clean = ChoreIntake.tidyName(name)
        ScrollView {
            VStack(alignment: .leading, spacing: 12) {
                HStack {
                    Text("Add your own").font(.app(.headline)).foregroundStyle(Theme.accent)
                    Spacer()
                    Button("Cancel") { dismiss() }
                }
                TextField("What will you do?", text: $name)
                    .textFieldStyle(.roundedBorder).textInputAutocapitalization(.never)
                    .accessibilityIdentifier("own-name")
                Text("How long?").font(.app(.subheadline)).fontWeight(.bold).padding(.top, 6)
                HStack(spacing: 6) {
                    ForEach([5, 10, 15, 20, 25], id: \.self) { m in
                        Button { fb.tap(); minutes = m } label: {
                            Text("\(m)").font(.app(.callout)).fontWeight(.bold).frame(maxWidth: .infinity, minHeight: 40)
                                .background(minutes == m ? Theme.accent.opacity(0.25) : Color.clear, in: Capsule())
                                .overlay(Capsule().stroke(minutes == m ? Theme.accent : Color.done, lineWidth: 1))
                        }
                        .buttonStyle(.plain).accessibilityLabel("\(m) minutes").accessibilityIdentifier("own-minutes-\(m)")
                    }
                }
                Stepper("\(minutes) minutes", value: $minutes, in: ChoreIntake.minuteRange)
                Text("Worth \(ChoreIntake.make(name: "x", minutes: minutes).pts) points once it's approved. Only you see it in your list.")
                    .font(.app(.footnote)).foregroundStyle(.secondary)
                TermButton(label: "Add", enabled: clean != nil) {
                    if let clean { onAdd(clean, minutes); dismiss() }
                }
                .accessibilityIdentifier("own-add")
            }
            .padding(20)
        }
        .onAppear { minutes = suggested }
        .presentationDetents([.medium, .large])
    }
}

/// What's picked so far, in the card at the top of the profile: the minutes and how full the card
/// is, "Suggest a card" (or "Fill it up"), and "Lock in my card" (or, in a bonus round, "Log
/// these chores"). As on Android (`PickerControls`).
private struct PickerControls: View {
    @EnvironmentObject var store: AppStore
    @EnvironmentObject var fb: Feedback
    let playerId: String
    let pool: [EnrichedChore]
    let bonus: Bool
    /// Chores due today: "Suggest a card" puts them in first.
    var due: Set<String> = []
    let onConfirm: ([EnrichedChore]) -> Void
    private var draftKey: String { "\(playerId)|\(bonus)" }
    private var picked: [String] {
        get { store.pickDrafts[draftKey] ?? [] }
        nonmutating set { store.pickDrafts[draftKey] = newValue }
    }

    var body: some View {
        let chosen = pool.filter { picked.contains($0.id) }
        let total = chosen.reduce(0) { $0 + $1.currentMinutes }
        let ready = Engine.cardReady(chosen: chosen, pool: pool, bonus: bonus)
        let ink = Palette.heat.ink
        VStack(alignment: .leading, spacing: 8) {
            Text(bonus ? Phrase.count(total, "minute") : "\(total) of \(Engine.dailyMinutes) minutes")
                .font(.app(.headline)).fontWeight(.black)
                .padding(.top, 4)
            if !bonus {
                GeometryReader { g in
                    ZStack(alignment: .leading) {
                        Capsule().fill(ink.opacity(0.25))
                        Capsule().fill(ink).frame(width: g.size.width * min(1, CGFloat(total) / CGFloat(Engine.dailyMinutes)))
                    }
                }
                .frame(height: 6)
                .animation(.easeOut(duration: 0.2), value: total)
            }
            HStack(spacing: 8) {
                if !bonus {
                    Button {
                        fb.fill()
                        picked = Engine.suggestFill(pickedIds: picked, pool: pool, due: due)
                    } label: {
                        Text(chosen.isEmpty ? "Suggest a card" : "Fill it up")
                            .font(.app(.callout)).fontWeight(.bold).lineLimit(1).minimumScaleFactor(0.7)
                            .foregroundStyle(ink)
                            .frame(maxWidth: .infinity, minHeight: 44)
                            .background(ink.opacity(0.18), in: RoundedRectangle(cornerRadius: 14, style: .continuous))
                    }
                    .buttonStyle(BandPress())
                }
                Button { store.pickDrafts[draftKey] = nil; onConfirm(chosen) } label: {
                    Text(ready && bonus ? "Log \(chosen.count == 1 ? "this chore" : "these \(chosen.count) chores")"
                         : bonus ? "Pick the chores you did" : "Lock in my card")
                        .font(.app(.callout)).fontWeight(.bold).lineLimit(1).minimumScaleFactor(0.7)
                        .foregroundStyle(Palette.heat.stops[0].opacity(ready ? 1 : 0.7))
                        .frame(maxWidth: .infinity, minHeight: 44)
                        .background(ink.opacity(ready ? 1 : 0.45), in: RoundedRectangle(cornerRadius: 14, style: .continuous))
                }
                .buttonStyle(BandPress()).disabled(!ready)
                .accessibilityIdentifier("main")
            }
        }
        // Chime once when the card first becomes a full day.
        .onChange(of: ready) { _, now in if now && !bonus { fb.ready() } }
    }
}

private struct CardRunView: View {
    @EnvironmentObject var store: AppStore
    @EnvironmentObject var fb: Feedback
    @Environment(\.palette) private var palette
    let player: Player
    let card: Card
    let todays: [ChoreLog]
    /// Chores another player has in today: chore id → their name.
    let others: [String: String]
    /// Chores coming due tomorrow, listed under today's.
    var tomorrow: [Chore] = []
    let bonusLeft: Int
    let onBonus: () -> Void
    @State private var totalHeight: CGFloat = 0
    @State private var footerHeight: CGFloat = 0

    /// Whether the chores would be left less than about two rows of room beside a fixed footer. The
    /// footer is measured only where it's fixed: measured in the list too, a slightly different
    /// height there could flip it back and forth for ever.
    private var footerInline: Bool { totalHeight > 0 && totalHeight - footerHeight < Self.minChoreRoom }
    static let minChoreRoom: CGFloat = 280

    var body: some View {
        let rank = store.rank(player.id)
        // Approved wins; otherwise the latest log for a chore decides, so one redone after a rejection is awaiting again.
        let statusByChore = Engine.statusToday(todays)
        // Chores logged today that aren't on the card: bonus-round ones still standing, and ones a
        // parent rejected (from the bonus round, or from an earlier card that was rejected outright).
        var seen = Set(card.choreIds)
        let extras = todays.filter { seen.insert($0.choreId).inserted }
        let bonusLogs = extras.filter { statusByChore[$0.choreId] != Status.rejected }
        let rejectedExtras = extras.filter { statusByChore[$0.choreId] == Status.rejected }
        // On a card that isn't submitted yet, a chore someone else got in first stays visible, marked
        // taken, and is left out when the card is submitted.
        let lost = card.submitted ? [] : card.choreIds.filter { others[$0] != nil }
        let keep = card.choreIds.indices.filter { !lost.contains(card.choreIds[$0]) }
        let allChecked = !keep.isEmpty && keep.allSatisfy { card.checked[$0] }

        // One gradient down the whole day: the card, then the bonus round, then anything rejected.
        let rows = card.choreIds.count + bonusLogs.count + (card.submitted ? rejectedExtras.count : 0)
        // What's waiting for an admin today, by chore: those tiles get Yes and No, and the whole
        // card grows a little so every tile in it stays the same height.
        let waiting = card.submitted ? Self.waitingByChore(todays, statusByChore) : [:]
        let tileHeight: CGFloat = waiting.isEmpty ? 70 : 104
        let foot = footer(lost: lost, keep: keep, allChecked: allChecked, extras: extras, statusByChore: statusByChore)
        VStack(spacing: 0) {
            ScrollView {
                LazyVStack(spacing: 0) {
                    if waiting.count > 1 {
                        ApproveAllButton(playerId: player.id, logs: waiting.values.sorted { $0.timestamp < $1.timestamp }).padding(.top, 8)
                    }
                    SectionLabel("Today's card · \(Phrase.count(card.minutes.reduce(0, +), "minute"))")
                    LazyVGrid(columns: ChoreTile.columns, spacing: 10) {
                    ForEach(Array(card.choreIds.enumerated()), id: \.element) { i, id in
                        ChoreTile(name: store.choreName(id), minutes: card.minutes[i],
                                 escalLevel: waiting[id] == nil && i < card.escal.count ? card.escal[i] : 0, checked: card.checked[i],
                                 status: card.submitted ? (statusByChore[id] ?? Status.pending) : (lost.contains(id) ? ChoreTile.taken : nil),
                                 index: i, count: rows, minHeight: tileHeight, showsVerdict: waiting[id] == nil) {
                            fb.tick(!card.checked[i]); store.toggle(player, card, i)
                        }
                        .overlay(alignment: .bottomTrailing) { approveButtons(waiting[id]) }
                    }
                    }
                    .padding(.horizontal, 16)
                    if !bonusLogs.isEmpty {
                        SectionLabel("Bonus round")
                        LazyVGrid(columns: ChoreTile.columns, spacing: 10) {
                        ForEach(Array(bonusLogs.enumerated()), id: \.element.id) { i, l in
                            ChoreTile(name: l.choreName, minutes: Engine.choreMinutes(l, pool: store.poolById), checked: true, status: statusByChore[l.choreId],
                                     index: card.choreIds.count + i, count: rows, minHeight: tileHeight, showsVerdict: waiting[l.choreId] == nil)
                            .overlay(alignment: .bottomTrailing) { approveButtons(waiting[l.choreId]) }
                        }
                        }
                        .padding(.horizontal, 16)
                    }
                    // Kept off a card that's still being checked off, where it would only be in the way.
                    if card.submitted && !rejectedExtras.isEmpty {
                        SectionLabel("Turned down today")
                        LazyVGrid(columns: ChoreTile.columns, spacing: 10) {
                        ForEach(rejectedExtras) { l in
                            ChoreTile(name: l.choreName, minutes: Engine.choreMinutes(l, pool: store.poolById), checked: true, status: Status.rejected)
                        }
                        }
                        .padding(.horizontal, 16)
                    }
                    TomorrowStrip(chores: tomorrow)
                    // On a short screen (an iPhone Duo folded or open) the chores would get a strip of
                    // their own, so what sits under them scrolls with them instead.
                    if footerInline { foot.padding(.top, 8) }
                }
            }
            .scrollBounceBehavior(.basedOnSize)
            if !footerInline { foot.onGeometryChange(for: CGFloat.self) { $0.size.height } action: { footerHeight = $0 } }
        }
        .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { totalHeight = $0 }
        // Celebrate the first time this screen shows a new version (approval may have happened elsewhere).
        .task(id: rank.level) { if store.isNewLevel(player.id, rank.level) { fb.levelUp() } }
    }

    /// What sits under the chores: sending the card, or once it's sent, where it stands, the games and
    /// the bonus round.
    @ViewBuilder private func footer(lost: [String], keep: [Int], allChecked: Bool, extras: [ChoreLog],
                                     statusByChore: [String: String]) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            if !card.submitted {
                if !lost.isEmpty {
                    Text("Someone else got to the ones marked taken first, so they won't be sent.").font(.app(.footnote)).foregroundStyle(Color.done).padding(.horizontal, 20).padding(.bottom, 8)
                }
                TermButton(label: allChecked ? "Send it off for approval" : keep.isEmpty ? "Everything's been taken today. Change your picks" : "Check everything off first",
                           enabled: allChecked) {
                    store.submit(player, card); fb.submit()
                }
                HStack {
                    Spacer()
                    Button("Change my picks") { fb.tap(); store.clearCard(player) }.font(.app(.footnote)).fontWeight(.bold).foregroundStyle(Color.appText).frame(minHeight: 44)
                }
                .padding(.horizontal, 20)
            } else {
                // Say what's actually left: every chore logged today is pending, approved or rejected.
                let verdicts = (card.choreIds + extras.map(\.choreId)).map { statusByChore[$0] ?? Status.pending }
                let waiting = verdicts.filter { $0 == Status.pending }.count
                let rejected = verdicts.filter { $0 == Status.rejected }.count
                Group {
                    if waiting == verdicts.count { Text("Sent! Now it's waiting for an admin to look at it.").foregroundStyle(Color.done) }
                    else if waiting > 0 { Text("\(waiting) of \(verdicts.count) are still waiting for an admin.").foregroundStyle(Color.done) }
                    else if rejected == 0 { Text("Everything's approved. Nice work!").foregroundStyle(Theme.good) }
                    else if rejected == verdicts.count { Text("None of today's chores were approved.").foregroundStyle(Theme.bad) }
                    else { Text("\(verdicts.count - rejected) approved and \(rejected) turned down.").foregroundStyle(Color.done) }
                    if rejected > 0 {
                        Text("You can redo the turned-down ones in a bonus round.").font(.app(.footnote)).foregroundStyle(Color.done)
                    }
                }
                .font(.app(.callout)).fontWeight(.semibold).padding(.horizontal, 20).padding(.vertical, 10)
                GameButtons()
                if bonusLeft > 0 { OutlineButton(label: "Do a bonus round") { fb.tap(); onBonus() } }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    /// Yes and No in the corner of a waiting tile, in the lit tile's own colours.
    @ViewBuilder private func approveButtons(_ log: ChoreLog?) -> some View {
        if let log { ApproveButtons(log: log, ink: palette.ink, fill: palette.stops[0]).padding(8) }
    }

    /// Today's log still waiting for each chore that reads as waiting (the latest one, if it was
    /// sent again after being turned down).
    static func waitingByChore(_ todays: [ChoreLog], _ statusByChore: [String: String]) -> [String: ChoreLog] {
        var out: [String: ChoreLog] = [:]
        for l in todays where l.status == Status.pending && statusByChore[l.choreId] == Status.pending {
            if let had = out[l.choreId], had.timestamp > l.timestamp { continue }
            out[l.choreId] = l
        }
        return out
    }
}

/// The xp bar with the streak, GOAT wins and what's left to the next version, small enough that the
/// chores below get most of the screen. Tapping it opens their history.
private struct CompactStats: View {
    let rank: Rank
    let streak: Int
    var goatWins = 0
    var body: some View {
        VStack(spacing: 4) {
            GeometryReader { g in
                ZStack(alignment: .leading) {
                    Capsule().fill(Palette.heat.ink.opacity(0.25))
                    Capsule().fill(Palette.heat.ink).frame(width: g.size.width * CGFloat(rank.pct) / 100)
                }
            }
            .frame(height: 5)
            .animation(.easeOut(duration: 0.7), value: rank.pct)
            HStack {
                Text(streak == 0 ? "No streak yet" : "\(streak)-day streak · \(String(format: "%.1f", Engine.momentumMult(streak)))x points")
                Spacer()
                if goatWins > 0 { Text("🐐 \(goatWins)").accessibilityLabel("GOAT \(Phrase.count(goatWins, "time"))") }
                Text("\(rank.into) of \(rank.need) xp to \(rank.nextVersion)")
                Image(systemName: "chevron.right").font(.system(size: 9, weight: .bold))
            }
            .font(.app(.caption2)).fontWeight(.semibold).opacity(0.85)
        }
        .foregroundStyle(Palette.heat.ink)
    }
}

/// The games are apps of their own now. Each one's button shows only when that game is installed,
/// checked again whenever DOYOURWORK comes back to the front (say, after installing one). With
/// neither installed, nothing shows. As on Android (`GameButtons`).
private struct GameButtons: View {
    @EnvironmentObject var fb: Feedback
    @Environment(\.scenePhase) private var scenePhase
    @State private var installed: [GameApp] = []

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            if !installed.isEmpty {
                Text("Done for today. Time for a game?").font(.app(.callout)).fontWeight(.semibold)
                    .foregroundStyle(Color.done).padding(.horizontal, 20).padding(.top, 8).padding(.bottom, 4)
            }
            if installed.contains(.clearTheGrid) {
                TermButton(label: "Play Clear the Grid") { fb.unlock(); GameApp.clearTheGrid.open() }
                    .accessibilityIdentifier("play-clear-the-grid")
            }
            if installed.contains(.eatThePrey) {
                // The first game shown gets the bold button.
                if installed.contains(.clearTheGrid) {
                    OutlineButton(label: "Play Eat the Prey") { fb.unlock(); GameApp.eatThePrey.open() }
                        .accessibilityIdentifier("play-eat-the-prey")
                } else {
                    TermButton(label: "Play Eat the Prey") { fb.unlock(); GameApp.eatThePrey.open() }
                        .accessibilityIdentifier("play-eat-the-prey")
                }
            }
        }
        .onChange(of: scenePhase, initial: true) { _, phase in
            if phase == .active { installed = GameApp.allCases.filter(\.isInstalled) }
        }
    }
}
