import XCTest

/// Drives the real app in a simulator: setting a family up from nothing, a player's day from
/// picking chores to submitting, the bonus round, the save surviving a relaunch, and admin (behind
/// its PIN, on profiles, the feed, the family page and in Settings). Screenshots are attached to the
/// results.
///
/// The app is four pages swiped between, family · feed · chores · settings, under the heading
/// (docs/design/whiteboard-redesign.md). The same tests run on an iPhone (one page at a time) and
/// an iPad (the family on the left, the other pages on the right); the helpers below paper over
/// the difference in getting around.
///
/// Every launch passes `-uiTesting`, which gives the app a separate data folder. `-resetData`
/// starts from a fresh install; `-demoFamily` adds a family that's already set up (pat is the
/// admin, code 2468; riley and sam play); `-demoData` adds a made-up month of chores on top.
final class DOYOURWORKUITests: XCTestCase {
    private let wait: TimeInterval = 20
    /// For steps that wait on the sync server (making a join code, deleting the family there):
    /// the slow CI runners can take well over `wait` to hear back.
    private let serverWait: TimeInterval = 60
    private var isPad: Bool { UIDevice.current.userInterfaceIdiom == .pad }

    override func setUp() {
        continueAfterFailure = false
    }

    // MARK: Helpers

    private let adminCode = "2468"

    private func launch(_ extra: [String] = []) -> XCUIApplication {
        let app = XCUIApplication()
        app.launchArguments = ["-uiTesting"] + extra
        app.launch()
        XCTAssertTrue(app.staticTexts["DOYOURWORK"].waitForExistence(timeout: wait))
        return app
    }

    private func type(_ text: String, into field: XCUIElement) {
        XCTAssertTrue(field.waitForExistence(timeout: wait))
        field.tap()
        field.typeText(text)
    }

    /// Waits until `condition` holds, polling, for up to `timeout` seconds.
    @discardableResult
    private func until(_ timeout: TimeInterval, _ condition: () -> Bool) -> Bool {
        let deadline = Date().addingTimeInterval(timeout)
        while Date() < deadline {
            if condition() { return true }
            Thread.sleep(forTimeInterval: 0.25)
        }
        return condition()
    }

    /// Whether `element` is there and can be tapped. While an alert is up nothing behind it can
    /// be, and asking XCTest then fails the test ("activation point invalid"), so don't ask.
    private func isOnScreen(_ element: XCUIElement) -> Bool {
        // One snapshot, which throws rather than failing the test when the element has gone
        // between looks (a lazy stack unloading it, a page sliding away).
        guard let snap = try? element.snapshot() else { return false }
        let app = XCUIApplication()
        if snap.elementType != .alert, app.alerts.firstMatch.exists { return false }
        // Off screen, or still sliding in or out, XCTest can't work out where to tap it and fails
        // the test for asking, so only ask about something inside the window.
        let frame = snap.frame
        guard !frame.isEmpty, app.windows.firstMatch.frame.insetBy(dx: 1, dy: 1).contains(CGPoint(x: frame.midX, y: frame.midY)) else { return false }
        // Even then it can still be moving when XCTest asks, and XCTest records "activation point
        // invalid" as a failure; that only means "not yet", and the callers ask again.
        var hittable = false
        XCTExpectFailure("still moving", options: .nonStrict()) { hittable = element.isHittable }
        return hittable
    }

    /// Leaves a person's profile (and the bonus picker inside it), back to the pages, by its back
    /// chevron. With no profile open there's nothing to do.
    private func closeProfile(in app: XCUIApplication) {
        let back = app.buttons["back"]
        let feed = app.buttons["page-feed"]
        // A relaunch brings back the profile that was open, and it can still be sliding in when
        // this runs, so go by what's on screen for a while, not by one look.
        let deadline = Date().addingTimeInterval(wait)
        var tries = 0
        while Date() < deadline {
            let backShown = isOnScreen(back)
            if !backShown, isOnScreen(feed) { return }
            if backShown, tries < 5 { back.tap(); tries += 1 }
            Thread.sleep(forTimeInterval: 1)
        }
    }

    /// Whether the app is showing the family pane beside the other pages (an iPad app given a wide
    /// window): then the tab bar has no "family", since the family is always on the left.
    private func showsTwoPanes(_ app: XCUIApplication) -> Bool {
        closeProfile(in: app)
        XCTAssertTrue(app.buttons["page-feed"].waitForExistence(timeout: wait), "the tab bar should be along the bottom")
        return !app.buttons["page-family"].exists
    }

    /// Goes to one of the pages (family, feed, settings) by its button in the tab bar, closing a
    /// profile first if one is open. With two panes the family is always on the left, so there's
    /// nothing to tap for it.
    private func go(to page: String, in app: XCUIApplication) {
        if showsTwoPanes(app), page == "family" { return }
        let name = app.buttons["page-\(page)"]
        XCTAssertTrue(name.waitForExistence(timeout: wait), "the \(page) page should be there")
        // On a slow simulator a tap while a page is still sliding can be lost: tap again.
        for _ in 0..<3 where !name.isSelected {
            if name.isHittable { name.tap() }
            until(3) { name.isSelected }
        }
        XCTAssertTrue(name.isSelected, "the \(page) page should open")
        Thread.sleep(forTimeInterval: 0.4)   // let the page finish sliding in
    }

    /// Scrolls the page until `element` is on screen. It may not exist until it's scrolled near:
    /// grids only make what's close to being shown.
    private func reveal(_ element: XCUIElement, in app: XCUIApplication) {
        _ = element.waitForExistence(timeout: 3)
        // Short drags, a fifth of the screen each, so nothing is skipped past or left under the
        // heading or the tab bar between looks.
        // Drag in the element's own column: with two panes the middle of the screen is the gap
        // (or the fold) between them, and nothing scrolls there.
        // Until a grid makes the element, go by the tab bar, which sits under the pages' pane.
        func column() -> CGFloat {
            let width = app.frame.width
            guard width > 0 else { return 0.5 }
            // One snapshot each, which throws rather than failing the test if it went between looks.
            for guide in [element, app.buttons["page-feed"]] {
                if let frame = try? guide.snapshot().frame, !frame.isEmpty { return min(max(frame.midX / width, 0.05), 0.95) }
            }
            return 0.5
        }
        func drag(up: Bool) {
            let x = column()
            let from = app.coordinate(withNormalizedOffset: CGVector(dx: x, dy: up ? 0.6 : 0.4))
            let to = app.coordinate(withNormalizedOffset: CGVector(dx: x, dy: up ? 0.4 : 0.6))
            from.press(forDuration: 0.05, thenDragTo: to)
            Thread.sleep(forTimeInterval: 0.4)
        }
        for _ in 0..<15 where !isOnScreen(element) { drag(up: true) }
        for _ in 0..<15 where !isOnScreen(element) { drag(up: false) }
        // A page that's still sliding in, or redrawing after a change of look, settles in a moment.
        XCTAssertTrue(until(3) { self.isOnScreen(element) }, "\(element) should scroll into view")
    }

    /// Taps "Unlock" on Settings' "Admin settings" row, up to the admin PIN dialog, without
    /// entering it. On a slow simulator the tap, right after the page slides in, can be lost, so tap
    /// again while the PIN field hasn't shown up.
    private func openAdmin(in app: XCUIApplication) {
        go(to: "settings", in: app)
        let unlock = app.buttons["admin-unlock"]
        let field = app.secureTextFields["admin-pin"]
        for _ in 0..<3 where !field.exists {
            reveal(unlock, in: app)
            if isOnScreen(unlock) { unlock.tap() }
            _ = field.waitForExistence(timeout: wait / 3)
        }
        XCTAssertTrue(field.exists, "Unlock should ask for the admin PIN")
    }

    /// Types a PIN into the admin PIN dialog and taps its Unlock.
    private func enterPin(_ code: String, in app: XCUIApplication) {
        type(code, into: app.secureTextFields["admin-pin"])
        app.buttons["admin-pin-unlock"].tap()
    }

    /// Opens Settings' admin part: unlocks it with the PIN, unless admin is unlocked already (then
    /// it's open straight away).
    private func unlockAdmin(in app: XCUIApplication, code: String? = nil) {
        go(to: "settings", in: app)
        let open = app.buttons["add-chores"]
        let unlock = app.buttons["admin-unlock"]
        XCTAssertTrue(until(wait) { open.exists || unlock.exists }, "Settings should have its admin part")
        if !open.exists {
            openAdmin(in: app)
            enterPin(code ?? adminCode, in: app)
            // On a slow simulator a keystroke can be lost, leaving a short PIN that doesn't unlock.
            // Then the dialog is still up: clear the field and type the PIN once more.
            let field = app.secureTextFields["admin-pin"]
            if !open.waitForExistence(timeout: wait / 2), field.exists {
                field.tap()
                field.typeText(String(repeating: XCUIKeyboardKey.delete.rawValue, count: 12))
                enterPin(code ?? adminCode, in: app)
            }
        }
        XCTAssertTrue(open.waitForExistence(timeout: wait), "the right PIN opens Settings' admin part")
        XCTAssertTrue(app.secureTextFields["admin-pin"].waitForNonExistence(timeout: wait), "the PIN dialog goes once it's unlocked")
    }

    /// Scrolls Settings to one of its admin cards by its heading: "Chores", "Not doing chores",
    /// "Phones", "Backup" or "This phone". The chore list makes the page long, so it goes in big
    /// held drags (no fling) first, then settles with `reveal`.
    private func adminSection(_ name: String, in app: XCUIApplication) {
        let heading = app.staticTexts[name]
        XCTAssertTrue(heading.waitForExistence(timeout: wait), "Settings should have \(name)")
        let height = app.frame.height, width = app.frame.width
        for _ in 0..<20 where !isOnScreen(heading) {
            guard let f = try? heading.snapshot().frame, height > 0, width > 0 else { break }
            let below = f.midY > height / 2
            let x = min(max(f.midX / width, 0.05), 0.95)
            let from = app.coordinate(withNormalizedOffset: CGVector(dx: x, dy: below ? 0.75 : 0.3))
            let to = app.coordinate(withNormalizedOffset: CGVector(dx: x, dy: below ? 0.3 : 0.75))
            from.press(forDuration: 0.05, thenDragTo: to, withVelocity: .default, thenHoldForDuration: 0.15)
            Thread.sleep(forTimeInterval: 0.3)
        }
        reveal(heading, in: app)
    }

    /// Saves the backup in the system's save panel under a name of its own and waits for the app to
    /// say it was saved. Returns how the file's name starts, to find it again. Replacing an earlier
    /// file with the same name can hang the simulator's Files.
    @discardableResult
    private func confirmBackupSave(in app: XCUIApplication) throws -> String {
        let saveButton = app.buttons["Save"]
        // iOS's own save panel, not the app: on CI's simulators it sometimes never shows its Save
        // button, or spins forever after it. Skip rather than fail on what the app can't control.
        guard saveButton.waitForExistence(timeout: wait) else { throw XCTSkip("iOS's own save panel didn't finish on this simulator; backups are covered by BackupTests") }
        let day = DateFormatter(); day.locale = Locale(identifier: "en_US_POSIX"); day.dateFormat = "yyyy-MM-dd"
        // Today's backups all start with this; the field gets a random ending on top so this save
        // doesn't replace an earlier one. On a slow simulator the typing can lag or be lost, so the
        // file is found again by this start, not the full name.
        let name = "doyourwork-backup-\(day.string(from: Date()))"
        let field = app.textFields["DOCPicker.filenameTextField"]
        if field.waitForExistence(timeout: 5) {
            field.tap()
            let current = (field.value as? String) ?? ""
            field.typeText(String(repeating: XCUIKeyboardKey.delete.rawValue, count: current.count + 5)
                           + name + "-" + UUID().uuidString.prefix(6).lowercased())
        }
        saveButton.tap()
        let saved = app.staticTexts["Backup saved. Keep it somewhere safe, like Files or iCloud Drive."]
        let replace = app.buttons["Replace"]
        // A tap that lands while the panel is still loading does nothing, so tap Save again while
        // the panel is still up.
        let deadline = Date().addingTimeInterval(wait * 2)
        var lastTap = Date()
        while Date() < deadline && !saved.exists {
            if replace.exists {
                replace.tap()
                lastTap = Date()
            } else if saveButton.exists, saveButton.isHittable, Date().timeIntervalSince(lastTap) > 3 {
                saveButton.tap()
                lastTap = Date()
            }
            _ = saved.waitForExistence(timeout: 1)
        }
        // Still on the panel: iOS never finished saving. Off it without the message: the app's fault.
        if !saved.exists, app.textFields["DOCPicker.filenameTextField"].exists { throw XCTSkip("iOS's own save panel didn't finish on this simulator; backups are covered by BackupTests") }
        XCTAssertTrue(saved.exists, "the app should say the backup was saved")
        return name
    }

    /// Flips a switch. Tapping the middle of a labelled switch lands on its label, which does nothing.
    private func flip(_ toggle: XCUIElement) {
        XCTAssertTrue(toggle.waitForExistence(timeout: wait))
        let before = toggle.value as? String
        let inner = toggle.switches.firstMatch
        if inner.exists { inner.tap() } else { toggle.tap() }
        if (toggle.value as? String) == before {
            toggle.coordinate(withNormalizedOffset: CGVector(dx: 0.93, dy: 0.5)).tap()
        }
        XCTAssertNotEqual(toggle.value as? String, before, "the switch should have flipped")
    }

    /// A full-screen picture for the App Store listing, named "store-…" so CI can tell these from
    /// the other screenshots.
    private func storeScreenshot(_ name: String, of app: XCUIApplication) {
        Thread.sleep(forTimeInterval: 1.5)   // let screens finish sliding in and progress bars finish filling
        let attachment = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
        attachment.name = "store-\(name)"
        attachment.lifetime = .keepAlways
        add(attachment)
    }

    /// A person's tile on the family page: their shown name, plus ", N-day streak" if they have one.
    private func playerTile(_ name: String, in app: XCUIApplication) -> XCUIElement {
        app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH 'tile-' AND (label == %@ OR label BEGINSWITH %@)", name, name + ", ")).firstMatch
    }

    /// A person's name where it can be tapped to rename them: on the chores page's header card, and
    /// on the settings page's profile card. Only the one on the page that's showing is on screen.
    private func nameButton(_ name: String, in app: XCUIApplication) -> XCUIElement? {
        app.buttons.matching(NSPredicate(format: "label == %@ AND NOT (identifier BEGINSWITH 'tile-') AND NOT (identifier BEGINSWITH 'choose-')", name))
            .allElementsBoundByIndex.first { isOnScreen($0) }
    }

    /// One thing done on the feed: "Riley loaded the dishwasher today.", the time, and its verdict.
    /// The feed capitalises the name, so match it either way.
    private func feedItem(_ name: String, _ verdict: String, in app: XCUIApplication) -> XCUIElement {
        app.descendants(matching: .any).matching(NSPredicate(format: "label BEGINSWITH[c] %@ AND label ENDSWITH %@", name + " ", verdict)).firstMatch
    }

    /// `-demoData`'s month shows: on the feed, riley's approved chores and sam's waiting ones.
    private func assertDemoHistory(in app: XCUIApplication) {
        go(to: "feed", in: app)
        XCTAssertTrue(app.staticTexts["Today"].waitForExistence(timeout: wait), "the feed groups today's chores under Today")
        XCTAssertTrue(feedItem("riley", "approved", in: app).waitForExistence(timeout: wait), "riley's approved chores are on the feed")
        XCTAssertTrue(feedItem("sam", "waiting", in: app).exists, "sam's chores from today are waiting")
    }

    /// The big band button at the bottom of the picker and the card. The feed's dares button is the
    /// same kind of button, so rule that out.
    private func mainButton(in app: XCUIApplication) -> XCUIElement {
        app.buttons.matching(NSPredicate(format: "identifier == 'main' AND NOT (label BEGINSWITH 'Make a dare')")).firstMatch
    }

    private func uncheckedChores(in app: XCUIApplication) -> XCUIElementQuery {
        app.descendants(matching: .any).matching(NSPredicate(format: "value == 'not checked'"))
    }

    private func screenshot(_ name: String, of app: XCUIApplication) {
        let attachment = XCTAttachment(screenshot: app.screenshot())
        attachment.name = name
        attachment.lifetime = .keepAlways
        add(attachment)
    }

    private func nudgeUp(_ app: XCUIApplication) {
        let from = app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.55))
        let to = app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.40))
        from.press(forDuration: 0.05, thenDragTo: to)
    }

    /// Checks off every chore on the card and returns the submit button, now enabled.
    private func checkOffEverything(in app: XCUIApplication) -> XCUIElement {
        let submit = app.buttons["Send it off for approval"]
        // Go by time, not a count of tries: on a slow simulator the card and the button can take
        // a while to settle, and a tap that lands mid-animation does nothing.
        let deadline = Date().addingTimeInterval(wait * 4)
        while !submit.exists, Date() < deadline {
            let next = uncheckedChores(in: app).firstMatch
            if next.exists, next.isHittable {
                next.tap()
            } else if !submit.waitForExistence(timeout: 1) {
                nudgeUp(app)
            }
        }
        XCTAssertTrue(submit.waitForExistence(timeout: wait), "checking every chore off should enable submit")
        XCTAssertTrue(submit.isEnabled)
        return submit
    }

    /// Opens a player's profile, with their day: goes to the family page (with two panes, an iPad
    /// app given a wide window, it's always on the left) and taps their tile. The profile has their
    /// name on its header card, beside a back chevron.
    private func open(_ name: String, in app: XCUIApplication) {
        go(to: "family", in: app)
        let tile = playerTile(name, in: app)
        XCTAssertTrue(tile.waitForExistence(timeout: wait), "\(name) should be on the family page")
        let back = app.buttons["back"]
        func opened() -> Bool { isOnScreen(back) && nameButton(name, in: app) != nil }
        // On a slow simulator the profile can trail the tap, and a tap that lands while the page
        // is still settling can be lost: wait, and tap again.
        for _ in 0..<3 where !opened() {
            if isOnScreen(tile) { tile.tap() }
            until(wait / 3, opened)
        }
        XCTAssertTrue(opened(), "\(name)'s profile should open")
    }

    /// Opens settings for a person: their profile's camera button ("Photo and border") goes to
    /// settings with them chosen.
    private func openSettings(for name: String, in app: XCUIApplication) {
        open(name, in: app)
        let look = app.buttons["edit-look"]
        XCTAssertTrue(look.waitForExistence(timeout: wait), "on a phone that isn't someone's, anyone's look can be changed")
        look.tap()
        let settings = app.buttons["page-settings"]
        XCTAssertTrue(until(wait) { settings.exists && settings.isSelected }, "Photo and border goes to settings")
        XCTAssertTrue(until(wait) { self.nameButton(name, in: app) != nil }, "settings shows \(name)")
    }

    /// Taps an alert's button once the alert has stopped moving, by its position. On CI's
    /// simulators XCTest sometimes can't work out where an alert button is ("activation point
    /// invalid"): `isHittable` then fails the test, and `tap()` treats the button as blocked and
    /// lets its own interruption handler press the alert's Cancel. A coordinate tap does neither.
    /// While the alert is still coming in, its button can report an infinite frame, so only a
    /// frame that's on screen counts, and the tap goes to where that frame was seen.
    private func tapWhenReady(_ button: XCUIElement, _ what: String) {
        XCTAssertTrue(button.waitForExistence(timeout: wait), "\(what) should appear")
        let app = XCUIApplication()
        var last = CGRect.null
        var settled = CGRect.null
        let deadline = Date().addingTimeInterval(wait)
        while Date() < deadline {
            let now = button.exists ? button.frame : .null
            let onScreen = !now.isEmpty && !now.isInfinite && app.frame.contains(CGPoint(x: now.midX, y: now.midY))
            if onScreen, now == last { settled = now; break }
            last = onScreen ? now : .null
            Thread.sleep(forTimeInterval: 0.25)
        }
        XCTAssertFalse(settled.isNull, "\(what) should settle on screen")
        guard !settled.isNull else { return }
        // CI's simulators sometimes drop a synthesized tap on an alert outright: the alert stays,
        // with the button never even highlighted. Tap again while the button's still there.
        for _ in 0..<3 {
            app.coordinate(withNormalizedOffset: .zero)
                .withOffset(CGVector(dx: settled.midX, dy: settled.midY)).tap()
            if button.waitForNonExistence(timeout: 3) { return }
        }
        XCTFail("\(what) should close its alert when tapped")
    }

    /// Taps a button once it's there: on a slow simulator one that appears after the last tap
    /// (the card's band button, once a suggestion is in) can take a moment.
    private func tapOnceThere(_ button: XCUIElement) {
        XCTAssertTrue(button.waitForExistence(timeout: wait), "\(button) should appear")
        _ = until(wait) { button.isHittable }
        button.tap()
    }

    /// Taps `button` and waits for `shows`, what the tap opens. On the slow iPad simulator in CI a
    /// tap right after a scroll or a page sliding in can be lost, and then nothing opens: tap again,
    /// up to three times in all. Only while `button` is still on screen and `shows` hasn't come, so
    /// a tap that worked (a sheet now covering the button, or the button changed) isn't repeated.
    private func tap(_ button: XCUIElement, until shows: XCUIElement, _ message: String = "", file: StaticString = #filePath, line: UInt = #line) {
        XCTAssertTrue(button.waitForExistence(timeout: wait), "\(button) should appear", file: file, line: line)
        for attempt in 0..<3 {
            if shows.exists { return }
            if attempt == 0 { _ = until(wait / 2) { self.isOnScreen(button) } }
            if isOnScreen(button) { button.tap() }
            if shows.waitForExistence(timeout: attempt < 2 ? wait / 2 : wait) { return }
        }
        XCTAssertTrue(shows.exists, message.isEmpty ? "\(shows) should appear" : message, file: file, line: line)
    }

    /// Steps back once: out of the bonus picker, or out of a profile.
    private func goBack(in app: XCUIApplication) {
        let back = app.buttons.matching(NSPredicate(format: "label == 'Back'")).allElementsBoundByIndex.first { $0.isHittable }
        XCTAssertNotNil(back, "there should be a way back")
        back?.tap()
        Thread.sleep(forTimeInterval: 0.6)   // let it slide away
    }

    // MARK: Tests

    /// On a foldable (the iPhone Duo; `-sideRail` stands in for one here) the heading and the tab
    /// bar give way to a rail down the right-hand side, and its tabs stay while a profile is open:
    /// picking one closes the profile.
    func testAFoldableHasASideRail() {
        let app = XCUIApplication()
        app.launchArguments = ["-uiTesting", "-resetData", "-demoData", "-sideRail"]
        app.launch()
        let feed = app.buttons["page-feed"]
        XCTAssertTrue(feed.waitForExistence(timeout: wait))
        XCTAssertFalse(app.staticTexts["DOYOURWORK"].exists, "the heading should give way to the rail")
        let width = app.windows.firstMatch.frame.width
        XCTAssertGreaterThan(feed.frame.minX, width * 0.7, "the tabs should be down the right-hand side")
        if !showsTwoPanes(app) {
            XCTAssertGreaterThanOrEqual(feed.frame.minY, app.buttons["page-family"].frame.maxY - 1, "the tabs should be stacked")
        }
        open("riley", in: app)
        XCTAssertTrue(isOnScreen(feed), "the rail should stay beside a profile")
        feed.tap()
        XCTAssertTrue(app.staticTexts["Today"].waitForExistence(timeout: wait), "the rail's feed tab should go to the feed")
        XCTAssertTrue(until(wait) { !self.isOnScreen(app.buttons["back"]) }, "and close the profile")
    }

    func testADayFromPickingToSubmitting() {
        let app = launch(["-resetData", "-demoFamily"])

        // Family: both players, and nobody has a streak yet.
        go(to: "family", in: app)
        XCTAssertTrue(playerTile("riley", in: app).waitForExistence(timeout: wait))
        XCTAssertEqual(playerTile("riley", in: app).label, "riley, 0-day streak")
        XCTAssertEqual(playerTile("sam", in: app).label, "sam, 0-day streak")
        screenshot("01-home-empty", of: app)
        // Feed: nothing done yet.
        go(to: "feed", in: app)
        XCTAssertTrue(app.staticTexts["Nothing done yet this week. Chores show up here as they're sent in."].waitForExistence(timeout: wait))

        // Picker: nothing picked, so the card can't be locked in yet.
        open("riley", in: app)
        let main = mainButton(in: app)
        XCTAssertTrue(main.waitForExistence(timeout: wait))
        XCTAssertEqual(main.label, "Lock in my card")
        XCTAssertFalse(main.isEnabled)
        XCTAssertTrue(app.staticTexts["0 of 25 minutes"].exists)
        screenshot("02-picker-empty", of: app)

        // Suggest a full card, then lock it in.
        tapOnceThere(app.buttons["Suggest a card"])
        XCTAssertEqual(main.label, "Lock in my card")
        XCTAssertTrue(main.isEnabled)
        XCTAssertFalse(app.staticTexts["0 of 25 minutes"].exists, "the suggestion added minutes")
        screenshot("03-picker-suggested", of: app)
        main.tap()

        // Card: submit stays off until every chore is checked.
        XCTAssertTrue(app.buttons["Check everything off first"].waitForExistence(timeout: wait))
        XCTAssertFalse(mainButton(in: app).isEnabled)
        XCTAssertGreaterThan(uncheckedChores(in: app).count, 0)
        screenshot("04-card-unchecked", of: app)

        let submit = checkOffEverything(in: app)
        screenshot("05-card-checked", of: app)

        submit.tap()
        XCTAssertTrue(app.staticTexts["Sent! Now it's waiting for an admin to look at it."].waitForExistence(timeout: wait))
        XCTAssertEqual(uncheckedChores(in: app).count, 0, "a submitted card can't be unchecked")
        screenshot("06-card-submitted", of: app)

        // Bonus round: one extra chore, logged straight to pending.
        app.buttons["Do a bonus round"].tap()
        XCTAssertTrue(app.buttons["Pick the chores you did"].waitForExistence(timeout: wait))
        uncheckedChores(in: app).firstMatch.tap()
        let logOne = app.buttons["Log this chore"]
        XCTAssertTrue(logOne.waitForExistence(timeout: wait))
        screenshot("07-bonus-picker", of: app)
        logOne.tap()
        XCTAssertTrue(app.staticTexts["Bonus round"].waitForExistence(timeout: wait))
        XCTAssertTrue(app.staticTexts["Sent! Now it's waiting for an admin to look at it."].exists)
        screenshot("08-card-with-bonus", of: app)

        // Relaunch: the day is still there.
        app.terminate()
        let relaunched = launch()
        open("riley", in: relaunched)
        XCTAssertTrue(relaunched.staticTexts["Sent! Now it's waiting for an admin to look at it."].waitForExistence(timeout: wait))
        XCTAssertTrue(relaunched.staticTexts["Bonus round"].exists)

        // The other player's day is untouched.
        goBack(in: relaunched)
        open("sam", in: relaunched)
        XCTAssertTrue(relaunched.buttons["Suggest a card"].waitForExistence(timeout: wait))
    }

    /// Approving is on the person's profile, on every phone, behind the admin PIN: a wrong PIN gets
    /// nowhere, the right one approves, and for a few minutes after that it doesn't ask again. The
    /// feed has the same Yes and No.
    func testAdminGateAndApprovals() {
        let app = launch(["-resetData", "-demoData"])
        let pin = app.secureTextFields["admin-pin"]
        let yes = app.buttons.matching(NSPredicate(format: "label == 'Approve this chore'"))

        // sam's chores from today are waiting, each with its Yes.
        open("sam", in: app)
        XCTAssertTrue(yes.firstMatch.waitForExistence(timeout: wait), "sam's waiting chores have Yes on them")
        let waiting = yes.count
        XCTAssertGreaterThan(waiting, 2)
        screenshot("09-profile-approvals", of: app)

        // Yes asks for the PIN first. A wrong one gets nowhere.
        tapOnceThere(yes.firstMatch)
        XCTAssertTrue(pin.waitForExistence(timeout: wait), "Yes asks for the admin PIN")
        enterPin("definitely-not-it", in: app)
        XCTAssertTrue(app.staticTexts["That didn't match."].waitForExistence(timeout: wait))
        XCTAssertTrue(pin.exists, "the PIN dialog stays open after a wrong PIN")
        screenshot("09-admin-wrong-code", of: app)
        app.buttons["Cancel"].tap()
        XCTAssertTrue(pin.waitForNonExistence(timeout: wait))
        XCTAssertEqual(yes.count, waiting, "a wrong PIN must not approve anything")

        // The admin's PIN approves it.
        tapOnceThere(yes.firstMatch)
        enterPin(adminCode, in: app)
        XCTAssertTrue(pin.waitForNonExistence(timeout: wait))
        XCTAssertTrue(until(wait) { yes.count == waiting - 1 }, "the right PIN approves the chore")

        // Right after, the next Yes doesn't ask again.
        tapOnceThere(yes.firstMatch)
        XCTAssertFalse(pin.waitForExistence(timeout: 2), "unlocked, Yes doesn't ask again")
        XCTAssertTrue(until(wait) { yes.count == waiting - 2 })

        // The feed has the same buttons: turn one down there.
        closeProfile(in: app)
        go(to: "feed", in: app)
        let no = app.buttons.matching(NSPredicate(format: "label == 'Turn down this chore'")).firstMatch
        reveal(no, in: app)
        no.tap()
        XCTAssertFalse(pin.waitForExistence(timeout: 2), "still unlocked")
        XCTAssertTrue(feedItem("sam", "turned down", in: app).waitForExistence(timeout: wait), "turned down from the feed")
        screenshot("09b-feed-approvals", of: app)

        // Back on sam's profile, the rest are approved one by one.
        open("sam", in: app)
        var approved = 0
        // Each tile redraws as it's judged, so give the next one a moment to appear.
        while yes.firstMatch.waitForExistence(timeout: 2), approved < 30 { tapOnceThere(yes.firstMatch); approved += 1; Thread.sleep(forTimeInterval: 0.3) }
        XCTAssertEqual(approved, waiting - 3)
        XCTAssertTrue(label(startingWith: "\(waiting - 1) approved and 1 turned down", in: app).waitForExistence(timeout: wait))
    }

    /// A day's worth of one person's chores is approved with one tap on their profile, and the PIN
    /// box is ready to type into as soon as it opens.
    func testApproveAllOfADayInOneTap() {
        let app = launch(["-resetData", "-demoData"])
        open("sam", in: app)
        let all = app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Approve all' AND identifier BEGINSWITH 'approve-all-'")).firstMatch
        XCTAssertTrue(all.waitForExistence(timeout: wait), "sam has several chores waiting: there should be an approve-all")
        screenshot("09c-approve-all", of: app)
        all.tap()
        XCTAssertTrue(app.secureTextFields["admin-pin"].waitForExistence(timeout: wait))
        // No tap on the field first: it already has the keyboard.
        app.typeText(adminCode + "\n")
        XCTAssertTrue(app.staticTexts["Everything's approved. Nice work!"].waitForExistence(timeout: wait), "the PIN typed straight away should approve them all")
        XCTAssertFalse(app.buttons["Approve this chore"].exists)
    }

    /// A backup saved to Files brings the whole scoreboard back after erasing everything.
    func testBackupSurvivesErasingEverything() throws {
        let app = launch(["-resetData", "-demoData"])
        assertDemoHistory(in: app)
        unlockAdmin(in: app)
        adminSection("Backup", in: app)

        // Save: the system's save panel, into "On My iPhone/iPad".
        let save = app.buttons["save-backup"]
        XCTAssertTrue(save.waitForExistence(timeout: wait))
        save.tap()
        guard app.buttons["Save"].waitForExistence(timeout: wait) else { throw XCTSkip("iOS's own save panel didn't finish on this simulator; backups are covered by BackupTests") }
        screenshot("31-backup-save-panel", of: app)
        let backupName = try confirmBackupSave(in: app)
        XCTAssertTrue(app.buttons["OK"].waitForExistence(timeout: wait))
        tapWhenReady(app.buttons["OK"], "the saved message's OK")

        // Erase, then restore from the first screen, as a new phone would.
        adminSection("This phone", in: app)
        let erase = app.buttons["Erase everything…"]
        reveal(erase, in: app)
        erase.tap()
        app.buttons["Erase players, chores and points"].tap()
        let restore = app.buttons["restore-backup"]
        XCTAssertTrue(restore.waitForExistence(timeout: wait), "setup offers restoring a backup")
        restore.tap()
        // This test's file by name: the simulator can hold backups from other tests and earlier runs.
        let file = app.descendants(matching: .any).matching(NSPredicate(format: "label BEGINSWITH %@", backupName)).firstMatch
        // Older iOS opens the picker on Recents, which may not list the file yet: go to where it was saved.
        if !file.waitForExistence(timeout: 5) {
            for place in ["Browse", "On My iPhone", "On My iPad"] {
                let control = app.descendants(matching: .any).matching(NSPredicate(format: "label == %@ AND (elementType == %d OR elementType == %d OR elementType == %d)",
                                                                                   place, XCUIElement.ElementType.button.rawValue,
                                                                                   XCUIElement.ElementType.cell.rawValue, XCUIElement.ElementType.staticText.rawValue)).firstMatch
                if control.waitForExistence(timeout: 3) { control.tap() }
                if file.waitForExistence(timeout: 3) { break }
            }
        }
        guard file.waitForExistence(timeout: wait) else {
            throw XCTSkip("iOS's own file picker didn't list the backup on this simulator; restore is covered by BackupTests")
        }
        // Tap the file itself: on older iOS a tap on its name label (in the grid view) doesn't open it.
        let cell = app.cells.matching(NSPredicate(format: "label BEGINSWITH %@", backupName)).firstMatch
        if cell.exists { cell.tap() } else { file.tap() }
        let confirm = app.buttons["Replace everything here"]
        // Older iOS can select the file without opening it: open it.
        if !confirm.waitForExistence(timeout: 5) {
            let open = app.buttons["Open"]
            if open.waitForExistence(timeout: 3) { open.tap() }
            else if file.exists { file.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5)).withOffset(CGVector(dx: 0, dy: -60)).tap() }
        }
        // On some simulators (CI's), iOS's own file picker ignores taps from UI tests: the file is on
        // screen but never opens. Restoring itself is covered by BackupTests in DoYourWorkCore.
        guard confirm.waitForExistence(timeout: wait) else {
            throw XCTSkip("the system file picker didn't open the backup on this simulator; restore is covered by BackupTests")
        }
        XCTAssertTrue(app.staticTexts.matching(NSPredicate(format: "label CONTAINS '2 players, 27 chores'")).firstMatch.exists)
        screenshot("32-backup-restore-confirm", of: app)
        tapWhenReady(confirm, "the restore confirmation")

        // Everything's back: the month of history, and the admin's code.
        XCTAssertTrue(app.staticTexts.matching(NSPredicate(format: "label BEGINSWITH 'Restored:'")).firstMatch.waitForExistence(timeout: wait))
        tapWhenReady(app.buttons["OK"], "the restored message's OK")
        assertDemoHistory(in: app)
        go(to: "family", in: app)
        XCTAssertTrue(playerTile("riley", in: app).waitForExistence(timeout: wait))
        // Erasing locked admin again.
        unlockAdmin(in: app)

        // Restoring over a scoreboard that's set up, from Settings: it says so, and Settings stays
        // with the scoreboard intact.
        adminSection("Backup", in: app)
        let again = app.buttons["restore-backup"]
        reveal(again, in: app)
        again.tap()
        // The same system file picker as above, which on some simulators doesn't list the file or
        // ignores the tap; what's been checked so far stands.
        guard file.waitForExistence(timeout: wait) else {
            throw XCTSkip("iOS's own file picker didn't list the backup a second time on this simulator")
        }
        file.tap()
        let replaceHere = app.buttons["Replace everything here"]
        guard replaceHere.waitForExistence(timeout: wait) else {
            throw XCTSkip("the system file picker didn't open the backup a second time on this simulator")
        }
        XCTAssertTrue(app.staticTexts.matching(NSPredicate(format: "label CONTAINS 'replaced by it'")).firstMatch.exists,
                      "over an existing scoreboard the confirmation warns it will be replaced")
        tapWhenReady(replaceHere, "Replace everything here")
        XCTAssertTrue(app.staticTexts.matching(NSPredicate(format: "label BEGINSWITH 'Restored:'")).firstMatch.waitForExistence(timeout: wait))
        tapWhenReady(app.buttons["OK"], "the restored message's OK")
        assertDemoHistory(in: app)
    }

    /// From a fresh install to a working scoreboard, with chores written in the family's own words.
    func testSettingUpFromNothing() {
        let app = launch(["-resetData"])

        // No players are built in: a fresh install starts with the welcome.
        let start = app.buttons["Set up this device"]
        XCTAssertTrue(start.waitForExistence(timeout: wait))
        XCTAssertTrue(app.staticTexts["Everything stays on this device."].exists)
        XCTAssertTrue(app.staticTexts["No accounts, no sign-in, no ads, no tracking."].exists)
        XCTAssertFalse(app.buttons["admin-unlock"].exists)
        screenshot("20-setup-welcome", of: app)
        start.tap()

        // Who's in charge: a name and a code typed twice.
        let next = app.buttons["Next"]
        XCTAssertTrue(next.waitForExistence(timeout: wait))
        XCTAssertFalse(next.isEnabled)
        type("pat", into: app.textFields["admin-name"])
        type("2468", into: app.secureTextFields["admin-code"])
        type("246", into: app.secureTextFields["admin-code-again"])
        XCTAssertTrue(app.staticTexts["Those two codes don't match."].waitForExistence(timeout: wait))
        XCTAssertFalse(next.isEnabled)
        app.secureTextFields["admin-code-again"].typeText("8\n")
        XCTAssertFalse(app.staticTexts["Those two codes don't match."].exists)
        XCTAssertTrue(next.isEnabled)
        screenshot("21-setup-admin", of: app)
        next.tap()

        // Who's playing: one added with the button, one left in the box.
        XCTAssertTrue(app.staticTexts["Who's playing?"].waitForExistence(timeout: wait))
        XCTAssertFalse(next.isEnabled, "someone has to play")
        type("riley\n", into: app.textFields["player-name"])
        XCTAssertTrue(app.staticTexts["riley"].waitForExistence(timeout: wait))
        type("sam", into: app.textFields["player-name"])
        screenshot("22-setup-players", of: app)
        next.tap()

        // What needs doing: said in a sentence, sorted into a list.
        let own = app.buttons["Write or say your own"]
        XCTAssertTrue(own.waitForExistence(timeout: wait))
        XCTAssertTrue(app.buttons["Use the starter list"].exists)
        own.tap()
        type("We need to do the dishes and take out the trash, someone has to feed the dog for 5 minutes. Water plants", into: app.textViews["chore-text"])
        screenshot("23-setup-chores-written", of: app)
        app.buttons["Sort into chores"].tap()
        XCTAssertTrue(app.buttons["Add 4 chores"].waitForExistence(timeout: wait))
        for name in ["do the dishes", "take out the trash", "feed the dog", "water plants"] {
            XCTAssertTrue(app.textFields.matching(NSPredicate(format: "value == %@", name)).firstMatch.exists, "\(name) should be on the list")
        }
        XCTAssertTrue(app.descendants(matching: .any).matching(NSPredicate(format: "label == '5m'")).firstMatch.exists, "the time that was mentioned is kept")
        screenshot("24-setup-chores-sorted", of: app)
        app.buttons["Leave out water plants"].tap()
        let add = app.buttons["Add 3 chores"]
        XCTAssertTrue(add.waitForExistence(timeout: wait))
        add.tap()

        // The family: the two players, and not the admin, who doesn't do chores.
        XCTAssertTrue(playerTile("riley", in: app).waitForExistence(timeout: wait))
        XCTAssertTrue(playerTile("sam", in: app).exists)
        XCTAssertFalse(playerTile("pat", in: app).exists)
        screenshot("25-setup-done", of: app)

        // Their own three chores are what there is to pick, at their normal times: nothing starts overdue.
        open("riley", in: app)
        XCTAssertTrue(mainButton(in: app).waitForExistence(timeout: wait))
        XCTAssertEqual(uncheckedChores(in: app).count, 3)
        XCTAssertTrue(app.staticTexts["feed the dog"].exists || app.descendants(matching: .any)["feed the dog"].exists)
        XCTAssertFalse(app.staticTexts["!!"].exists)
        screenshot("26-own-chores-picker", of: app)
        goBack(in: app)

        // It's all still there after a restart, and the code chosen at setup unlocks admin.
        app.terminate()
        let relaunched = launch()
        go(to: "family", in: relaunched)
        XCTAssertTrue(playerTile("sam", in: relaunched).waitForExistence(timeout: wait))
        XCTAssertFalse(relaunched.buttons["Set up this device"].exists)
        unlockAdmin(in: relaunched)
    }

    /// Admins add people from the family page, change them from their profile, and change the chore
    /// list in Settings. Admin locks again when the app goes to the background.
    func testAdminsChangePlayersAndChores() {
        let app = launch(["-resetData", "-demoFamily"])
        let pin = app.secureTextFields["admin-pin"]

        // Add a person: the family page's last tile, behind the PIN.
        go(to: "family", in: app)
        let add = app.buttons["add-person"]
        reveal(add, in: app)
        add.tap()
        XCTAssertTrue(pin.waitForExistence(timeout: wait), "adding someone asks for the admin PIN")
        enterPin(adminCode, in: app)
        let save = app.buttons["Save"]
        XCTAssertTrue(save.waitForExistence(timeout: wait))
        XCTAssertFalse(save.isEnabled, "a player needs a name")
        type("sam", into: app.textFields["member-name"])
        XCTAssertTrue(app.staticTexts["Someone already has that name."].waitForExistence(timeout: wait))
        XCTAssertFalse(save.isEnabled)
        app.textFields["member-name"].typeText("antha")
        XCTAssertTrue(save.isEnabled)
        save.tap()
        XCTAssertTrue(playerTile("samantha", in: app).waitForExistence(timeout: wait))

        // Make her an admin, from her profile's Edit: that needs a code of her own. Still
        // unlocked, so it doesn't ask again.
        open("samantha", in: app)
        tapOnceThere(app.buttons["edit-person"])
        XCTAssertFalse(pin.waitForExistence(timeout: 2), "still unlocked")
        flip(app.switches["Admin"])
        XCTAssertFalse(save.isEnabled, "an admin needs a code")
        type("1357", into: app.secureTextFields["member-code"])
        XCTAssertTrue(save.isEnabled)
        screenshot("27-admin-edit-player", of: app)
        save.tap()
        XCTAssertTrue(save.waitForNonExistence(timeout: wait))
        closeProfile(in: app)

        // pat runs the scoreboard without doing chores, so pat is edited in Settings. The last
        // admin couldn't be removed, but with two either can go.
        unlockAdmin(in: app)
        adminSection("Not doing chores", in: app)
        let editPat = app.buttons["Edit pat"]
        reveal(editPat, in: app)
        tap(editPat, until: save)
        XCTAssertTrue(app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Remove pat'")).firstMatch.exists, "with two admins, either can go")
        app.buttons["Cancel"].tap()
        XCTAssertTrue(save.waitForNonExistence(timeout: wait))

        // Add a chore in plain words, then find it on the list.
        adminSection("Chores", in: app)
        tap(app.buttons["add-chores"], until: app.textViews["chore-text"])
        type("feed the fish 2 minutes, make bed", into: app.textViews["chore-text"])
        app.buttons["Sort into chores"].tap()
        let addOne = app.buttons["Add 1 chore"]
        XCTAssertTrue(addOne.waitForExistence(timeout: wait), "make bed is already on the list, so only the fish is new")
        addOne.tap()
        XCTAssertTrue(app.buttons["Edit feed the fish"].waitForExistence(timeout: wait))
        XCTAssertTrue(app.staticTexts["28 chores"].exists)
        screenshot("29-admin-chores", of: app)

        // Put away and picked up again, admin is locked; her code unlocks it too.
        XCUIDevice.shared.press(.home)
        Thread.sleep(forTimeInterval: 2)
        app.activate()
        go(to: "settings", in: app)
        XCTAssertTrue(app.buttons["admin-unlock"].waitForExistence(timeout: wait), "going to the background locks admin")
        unlockAdmin(in: app, code: "1357")
    }

    /// A chore on a schedule: set in its editor, it goes to the top of the picker marked "due today"
    /// on its day (and, the only one due, starred as the chore of the day), "Suggest a card" puts it
    /// in, and one due tomorrow is listed under the chores.
    func testAChoreOnAScheduleIsDueOnItsDay() {
        let app = launch(["-resetData", "-demoFamily"])
        unlockAdmin(in: app)
        adminSection("Chores", in: app)
        tapOnceThere(app.buttons["add-chores"])
        // The fish every 3 days, said in the list itself: never fed, so due today.
        type("feed the fish 2 minutes every 3 days, water the plants", into: app.textViews["chore-text"])
        app.buttons["Sort into chores"].tap()
        let addTwo = app.buttons["Add 2 chores"]
        XCTAssertTrue(addTwo.waitForExistence(timeout: wait))
        XCTAssertTrue(app.staticTexts["Every 3 days"].exists, "the review says how often it was said to come round")
        screenshot("39-intake-schedule", of: app)
        addTwo.tap()
        let save = app.buttons["Save"]
        XCTAssertTrue(app.staticTexts["Every 3 days"].waitForExistence(timeout: wait), "the list says how often it comes round")

        // Its editor opens on that schedule.
        let editFish = app.buttons["Edit feed the fish"]
        reveal(editFish, in: app)
        editFish.tap()
        XCTAssertTrue(app.steppers["chore-every"].waitForExistence(timeout: wait))
        XCTAssertEqual(app.steppers["chore-every"].label, "Every 3 days")
        app.buttons["Cancel"].tap()
        XCTAssertTrue(save.waitForNonExistence(timeout: wait))

        // The plants on tomorrow's day of the week.
        let tomorrow = Calendar.current.component(.weekday, from: Date().addingTimeInterval(86_400))
        let editPlants = app.buttons["Edit water the plants"]
        reveal(editPlants, in: app)
        editPlants.tap()
        XCTAssertTrue(save.waitForExistence(timeout: wait))
        app.buttons["Set days"].tap()
        XCTAssertFalse(save.isEnabled, "set days needs a day")
        app.buttons["weekday-\(tomorrow)"].tap()
        XCTAssertTrue(save.isEnabled)
        screenshot("40-chore-schedule", of: app)
        save.tap()
        XCTAssertTrue(save.waitForNonExistence(timeout: wait))

        open("riley", in: app)
        // The only chore due today, so it's also the chore of the day: starred, worth double.
        let fish = app.descendants(matching: .any).matching(NSPredicate(format: "label == 'feed the fish, due today, chore of the day, double points'")).firstMatch
        XCTAssertTrue(fish.waitForExistence(timeout: wait), "the fish is marked due today, and is the chore of the day")
        XCTAssertFalse(app.descendants(matching: .any).matching(NSPredicate(format: "label == 'water the plants, due today'")).firstMatch.exists,
                       "the plants aren't due till tomorrow")
        let ahead = app.descendants(matching: .any)["tomorrow"]
        reveal(ahead, in: app)
        XCTAssertTrue(ahead.label.contains("water the plants"), "tomorrow's chores are listed: \(ahead.label)")
        XCTAssertFalse(ahead.label.contains("feed the fish"))
        reveal(fish, in: app)
        tapOnceThere(app.buttons["Suggest a card"])
        XCTAssertTrue(until(wait) { fish.value as? String == "checked" }, "a suggested card starts with what's due")
        screenshot("41-picker-due-today", of: app)
    }

    /// Everything the app holds can be wiped from inside it.
    func testEraseEverythingStartsOver() throws {
        let app = launch(["-resetData", "-demoData"])
        assertDemoHistory(in: app)
        unlockAdmin(in: app)
        adminSection("This phone", in: app)
        let erase = app.buttons["Erase everything…"]
        reveal(erase, in: app)
        screenshot("30-admin-this-phone", of: app)
        let confirm = app.buttons["Erase players, chores and points"]
        tap(erase, until: confirm, "Erase everything asks to confirm")
        confirm.tap()

        // Back to a fresh install, and it stays that way after a restart.
        XCTAssertTrue(app.buttons["Set up this device"].waitForExistence(timeout: wait))
        XCTAssertFalse(playerTile("riley", in: app).exists)
        app.terminate()
        let relaunched = launch()
        XCTAssertTrue(relaunched.buttons["Set up this device"].waitForExistence(timeout: wait))
        XCTAssertFalse(playerTile("riley", in: relaunched).exists)
        XCTAssertFalse(relaunched.buttons["page-feed"].exists, "no pages until it's set up again")
    }

    func testDemoHistoryShowsTheDailyLogAndVerdicts() {
        let app = launch(["-resetData", "-demoData"])

        // The family: the steady player is on a streak (they took every ninth day off, not today).
        go(to: "family", in: app)
        let riley = playerTile("riley", in: app)
        XCTAssertTrue(riley.waitForExistence(timeout: wait))
        XCTAssertTrue(riley.label.hasSuffix("-day streak") && riley.label != "riley, 0-day streak", riley.label)
        screenshot("10-home-with-history", of: app)

        // The feed: this week's chores, newest first, with their verdicts.
        assertDemoHistory(in: app)
        XCTAssertTrue(app.staticTexts["Yesterday"].exists, "earlier days get their own heading")
        screenshot("13-feed-with-history", of: app)

        // However far the feed is pushed, the heading stays where it is.
        let title = app.staticTexts["DOYOURWORK"]
        let before = title.frame
        feedItem("riley", "approved", in: app).swipeUp()
        XCTAssertEqual(title.frame, before, "the heading shouldn't scroll away")
        XCTAssertTrue(title.isHittable)
        screenshot("14-home-pushed-up", of: app)

        // The second player's chores for today are waiting on an admin.
        open("sam", in: app)
        XCTAssertTrue(app.staticTexts["Sent! Now it's waiting for an admin to look at it."].waitForExistence(timeout: wait))
        screenshot("11-card-awaiting", of: app)

        // The first player's are approved, and a month of approved chores levels you up.
        open("riley", in: app)
        XCTAssertTrue(app.staticTexts["Everything's approved. Nice work!"].waitForExistence(timeout: wait))
        let version = app.staticTexts.matching(NSPredicate(format: "label CONTAINS ' this week'")).firstMatch
        XCTAssertTrue(version.exists)
        XCTAssertFalse(version.label.hasPrefix("v1.0 "), version.label)
        screenshot("12-card-approved", of: app)
    }

    /// A bug we shipped: chores were submitted under a player's name, a parent rejected them all, and
    /// the player was stuck — a card of ✗s, nothing left to pick, "already submitted" for the day.
    /// A rejected day isn't a finished day: they get the picker back and can submit a new card.
    func testARejectedDayStartsOver() {
        let app = launch(["-resetData", "-demoData", "-demoRejectedDay"])

        open("sam", in: app)
        let main = mainButton(in: app)
        XCTAssertTrue(main.waitForExistence(timeout: wait))
        XCTAssertEqual(main.label, "Lock in my card", "a day of rejections should offer the picker, not a finished card")
        XCTAssertFalse(main.isEnabled)
        XCTAssertTrue(app.staticTexts["Today's earlier chores were turned down, so let's build a new card."].exists)
        // The other player's six approved chores are spoken for today.
        XCTAssertTrue(app.staticTexts["Someone else already has 6 of today's chores."].exists)
        XCTAssertFalse(app.buttons["Do a bonus round"].exists)
        screenshot("15-rejected-day-picker", of: app)

        tapOnceThere(app.buttons["Suggest a card"])
        XCTAssertEqual(main.label, "Lock in my card")
        main.tap()
        checkOffEverything(in: app).tap()

        // The new card is in and waiting; nothing on it reads as rejected.
        let waiting = app.staticTexts.matching(NSPredicate(format: "label CONTAINS 'waiting for an admin'")).firstMatch
        XCTAssertTrue(waiting.waitForExistence(timeout: wait))
        XCTAssertEqual(uncheckedChores(in: app).count, 0)
        screenshot("16-rejected-day-resubmitted", of: app)

        // Someone else's day is untouched.
        goBack(in: app)
        open("riley", in: app)
        XCTAssertTrue(app.staticTexts["Everything's approved. Nice work!"].waitForExistence(timeout: wait))
    }

    /// The games are apps of their own: a sent card only offers one that's installed. Neither is
    /// on the test simulator, so no game button (and no "Time for a game?") shows.
    func testAFinishedDayOnlyOffersInstalledGames() {
        let app = launch(["-resetData", "-demoFamily"])
        open("riley", in: app)
        tapOnceThere(app.buttons["Suggest a card"])
        mainButton(in: app).tap()
        checkOffEverything(in: app).tap()
        let sent = app.staticTexts.matching(NSPredicate(format: "label CONTAINS 'waiting for an admin'")).firstMatch
        XCTAssertTrue(sent.waitForExistence(timeout: wait))
        XCTAssertFalse(app.buttons["play-clear-the-grid"].exists, "Clear the Grid isn't installed")
        XCTAssertFalse(app.buttons["play-eat-the-prey"].exists, "Eat the Prey isn't installed")
        XCTAssertFalse(app.staticTexts["Done for today. Time for a game?"].exists)
    }

    /// A display name is a nickname on top of the username: it shows everywhere the player does,
    /// survives a relaunch, and can be dropped again, leaving the username as it was.
    func testADisplayNameSitsOnTopOfTheUsername() {
        let app = launch(["-resetData", "-demoFamily"])
        let nickname = "xX_D1no_K1ng_Xx"

        // A player gives themselves a display name from their own day: no admin needed. Their
        // name on the header card is what's tapped.
        open("sam", in: app)
        nameButton("sam", in: app)?.tap()
        let field = app.alerts.textFields.firstMatch
        XCTAssertTrue(field.waitForExistence(timeout: wait), "tapping the name asks for a display name")
        XCTAssertTrue(app.alerts["Display name"].exists)
        field.typeText(nickname)
        app.alerts.buttons["Save"].tap()

        // It replaces the username wherever the player is shown…
        XCTAssertTrue(until(wait) { self.nameButton(nickname, in: app) != nil }, "the header card shows the new name")
        XCTAssertTrue(mainButton(in: app).waitForExistence(timeout: wait), "their day still opens as normal")
        go(to: "family", in: app)
        XCTAssertTrue(playerTile(nickname, in: app).waitForExistence(timeout: wait))
        XCTAssertFalse(playerTile("sam", in: app).exists)
        XCTAssertTrue(playerTile("riley", in: app).exists, "nobody else's name changes")
        screenshot("19-display-name", of: app)

        // …is still there after the app restarts…
        app.terminate()
        let relaunched = launch()
        go(to: "family", in: relaunched)
        XCTAssertTrue(playerTile(nickname, in: relaunched).waitForExistence(timeout: wait))

        // …and comes off again, from the name on the settings page's profile card, with the
        // username underneath untouched.
        openSettings(for: nickname, in: relaunched)
        nameButton(nickname, in: relaunched)?.tap()
        XCTAssertTrue(relaunched.alerts.buttons["Use my username"].waitForExistence(timeout: wait))
        relaunched.alerts.buttons["Use my username"].tap()
        XCTAssertTrue(until(wait) { self.nameButton("sam", in: relaunched) != nil }, "the profile card shows the username again")
        go(to: "family", in: relaunched)
        XCTAssertTrue(playerTile("sam", in: relaunched).waitForExistence(timeout: wait))
        XCTAssertFalse(playerTile(nickname, in: relaunched).exists)
    }

    /// Everyone has a character on their tile. A player picks their own from the settings page, it
    /// survives a relaunch, and nobody else can take it while it's theirs.
    func testAPlayerPicksTheirOwnCharacter() {
        let app = launch(["-resetData", "-demoFamily"])
        let robot = app.buttons["character-robot"]
        /// Opens the character picker on someone's settings.
        func pickCharacter(_ name: String, in app: XCUIApplication) {
            openSettings(for: name, in: app)
            let change = app.buttons["Change character"]
            reveal(change, in: app)
            change.tap()
            XCTAssertTrue(app.buttons["character-robot"].waitForExistence(timeout: wait), "the character picker should open")
        }

        // Sam starts with one given from their username, and swaps it for the robot.
        pickCharacter("sam", in: app)
        XCTAssertTrue(robot.isEnabled)
        XCTAssertFalse(robot.isSelected, "sam doesn't start as the robot")
        screenshot("20-pick-a-character", of: app)
        robot.tap()
        XCTAssertTrue(robot.waitForNonExistence(timeout: wait), "picking one closes the picker")
        pickCharacter("sam", in: app)
        XCTAssertTrue(robot.isSelected, "the robot is sam's now")
        app.buttons["Done"].tap()
        XCTAssertTrue(robot.waitForNonExistence(timeout: wait))

        // Riley sees the robot is Sam's and can't have it.
        pickCharacter("riley", in: app)
        XCTAssertFalse(robot.isEnabled, "the robot is sam's")
        XCTAssertEqual(robot.value as? String, "sam has this one")
        app.buttons["Done"].tap()
        XCTAssertTrue(robot.waitForNonExistence(timeout: wait))

        // Still Sam's after the app restarts.
        app.terminate()
        let relaunched = launch()
        pickCharacter("sam", in: relaunched)
        XCTAssertTrue(relaunched.buttons["character-robot"].isSelected)
    }

    /// A person picks a border to wear from the borders they've earned, on the settings page. One
    /// they haven't earned can't be picked. It's still theirs after a relaunch.
    func testAPlayerPicksABorder() {
        let app = launch(["-resetData", "-demoData"])
        func border(_ id: String, in app: XCUIApplication) -> XCUIElement { app.buttons["border-\(id)"] }

        // riley has a month of chores behind them (about 2700 points): the ring, the puppy and
        // hearts are theirs to wear, the halo (5000) isn't yet. Nothing's worn to begin with.
        openSettings(for: "riley", in: app)
        XCTAssertTrue(app.staticTexts["Borders"].waitForExistence(timeout: wait))
        XCTAssertTrue(border("none", in: app).waitForExistence(timeout: wait))
        XCTAssertTrue(border("none", in: app).isSelected, "no border until one is picked")
        reveal(border("ring", in: app), in: app)
        XCTAssertTrue(border("ring", in: app).isEnabled, "the ring is unlocked from 0 points")
        XCTAssertTrue(border("puppy", in: app).isEnabled, "the puppy unlocks at 50 points")
        reveal(border("hearts", in: app), in: app)
        XCTAssertTrue(border("hearts", in: app).isEnabled, "hearts unlock at 500 points")
        reveal(border("halo", in: app), in: app)
        XCTAssertFalse(border("halo", in: app).isEnabled, "the halo needs 5000 points")
        // The number is written the phone's way ("5,000" here), so only its shape is checked.
        let haloValue = border("halo", in: app).value as? String ?? ""
        XCTAssertTrue(haloValue.hasPrefix("unlocks at 5") && haloValue.hasSuffix("000 points"), haloValue)

        let hearts = border("hearts", in: app)
        reveal(hearts, in: app)
        hearts.tap()
        XCTAssertTrue(until(wait) { hearts.isSelected }, "the border tapped is the one worn")
        XCTAssertEqual(hearts.value as? String, "wearing")
        reveal(border("none", in: app), in: app)
        XCTAssertFalse(border("none", in: app).isSelected)
        XCTAssertFalse(border("ring", in: app).isSelected)
        screenshot("21-pick-a-border", of: app)

        // A locked one does nothing.
        let halo = border("halo", in: app)
        reveal(halo, in: app)
        halo.tap()
        XCTAssertFalse(halo.isSelected)
        reveal(hearts, in: app)
        XCTAssertTrue(hearts.isSelected, "a locked border can't be picked")

        // Still worn after the app restarts.
        app.terminate()
        let relaunched = launch()
        openSettings(for: "riley", in: relaunched)
        reveal(border("hearts", in: relaunched), in: relaunched)
        XCTAssertTrue(border("hearts", in: relaunched).isSelected)
    }

    /// One chore, one person, per day — including when two players go for the same chores at once.
    func testAChoreCanOnlyBeOnePersonsEachDay() {
        let app = launch(["-resetData", "-demoFamily"])

        // sam builds a card but doesn't submit it yet.
        open("sam", in: app)
        tapOnceThere(app.buttons["Suggest a card"])
        tap(app.buttons["Lock in my card"], until: app.buttons["Check everything off first"])
        let onCard = uncheckedChores(in: app).count
        XCTAssertGreaterThan(onCard, 0)

        // riley is offered the same suggestion, takes it, and gets it in first.
        goBack(in: app)
        open("riley", in: app)
        tapOnceThere(app.buttons["Suggest a card"])
        tap(app.buttons["Lock in my card"], until: app.buttons["Check everything off first"])
        checkOffEverything(in: app).tap()
        XCTAssertTrue(app.staticTexts["Sent! Now it's waiting for an admin to look at it."].waitForExistence(timeout: wait))

        // Back on sam's card every chore now reads as taken, and it can't be submitted.
        goBack(in: app)
        open("sam", in: app)
        let blocked = app.buttons["Everything's been taken today. Change your picks"]
        XCTAssertTrue(blocked.waitForExistence(timeout: wait))
        XCTAssertFalse(blocked.isEnabled)
        XCTAssertEqual(uncheckedChores(in: app).count, 0, "taken chores can't be checked off")
        XCTAssertTrue(app.staticTexts["Someone else got to the ones marked taken first, so they won't be sent."].exists)
        screenshot("17-card-all-taken", of: app)

        // Picking again offers only what's left, and that card goes in.
        app.buttons["Change my picks"].tap()
        let taken = app.staticTexts.matching(NSPredicate(format: "label BEGINSWITH 'Someone else already has'")).firstMatch
        XCTAssertTrue(taken.waitForExistence(timeout: wait))
        XCTAssertTrue(taken.label.contains(onCard == 1 ? "has one of" : "has \(onCard) of"), taken.label)
        screenshot("18-picker-with-taken", of: app)
        tapOnceThere(app.buttons["Suggest a card"])
        tap(app.buttons["Lock in my card"], until: app.buttons["Check everything off first"])
        checkOffEverything(in: app).tap()
        XCTAssertTrue(app.staticTexts["Sent! Now it's waiting for an admin to look at it."].waitForExistence(timeout: wait))
    }

    /// Takes the six pictures for the App Store listing, with `-screenshots`' made-up family. CI
    /// runs this on the simulators whose screens match the sizes App Store Connect asks for and
    /// uploads the results (see ios/AppStore/SUBMISSION.md).
    func testAppStoreScreenshots() {
        // 2. A fresh install: what the app is and what it doesn't do with your data.
        let fresh = launch(["-resetData", "-screenshots"])
        XCTAssertTrue(fresh.buttons["Set up this device"].waitForExistence(timeout: wait))
        storeScreenshot("02-private-by-design", of: fresh)
        fresh.terminate()

        // 1. The family: everyone's tile, with their streaks.
        let app = launch(["-resetData", "-demoData", "-screenshots"])
        go(to: "family", in: app)
        XCTAssertTrue(playerTile("sockninja", in: app).waitForExistence(timeout: wait))
        if showsTwoPanes(app) {
            // The right-hand side would only ask who's doing chores: show a day waiting on an admin.
            open("dishwizard", in: app)
            XCTAssertTrue(app.staticTexts["Sent! Now it's waiting for an admin to look at it."].waitForExistence(timeout: wait))
        }
        storeScreenshot("01-scoreboard", of: app)

        // 3. Picking today's chores, with a suggested card.
        open("broomrider", in: app)
        let main = mainButton(in: app)
        XCTAssertTrue(main.waitForExistence(timeout: wait))
        tapOnceThere(app.buttons["Suggest a card"])
        XCTAssertEqual(main.label, "Lock in my card")
        storeScreenshot("03-pick-chores", of: app)

        // 4. The card, partly checked off.
        main.tap()
        XCTAssertTrue(app.buttons["Check everything off first"].waitForExistence(timeout: wait))
        for _ in 0..<2 {
            let next = uncheckedChores(in: app).firstMatch
            XCTAssertTrue(next.waitForExistence(timeout: wait))
            next.tap()
        }
        storeScreenshot("04-todays-card", of: app)

        // 6. A profile with today's chores waiting for a yes or no.
        open("dishwizard", in: app)
        XCTAssertTrue(app.buttons["Approve this chore"].firstMatch.waitForExistence(timeout: wait))
        storeScreenshot("06-approvals", of: app)

        // 5. A household's own chores, said in a sentence and sorted into a list.
        unlockAdmin(in: app)
        adminSection("Chores", in: app)
        tap(app.buttons["add-chores"], until: app.textViews["chore-text"])
        type("Wash the car, walk the dog for 15 minutes, feed the fish and tidy the playroom. Clean out the fridge", into: app.textViews["chore-text"])
        app.buttons["Sort into chores"].tap()
        XCTAssertTrue(app.buttons["Add 5 chores"].waitForExistence(timeout: wait))
        storeScreenshot("05-your-own-chores", of: app)
    }

    func testIPadShowsTheListAndTheDaySideBySide() throws {
        try XCTSkipUnless(isPad, "two panes are the iPad layout")
        let app = launch(["-resetData", "-demoData"])
        try XCTSkipUnless(showsTwoPanes(app), "the app's window is too narrow for two panes; give it the whole screen")
        let sent = app.staticTexts["Sent! Now it's waiting for an admin to look at it."]
        let approved = app.staticTexts["Everything's approved. Nice work!"]

        // Nothing picked yet: the family on the left, the feed on the right. Only the right-hand
        // pages are in the tab bar.
        XCTAssertTrue(feedItem("riley", "approved", in: app).waitForExistence(timeout: wait))
        XCTAssertTrue(isOnScreen(playerTile("riley", in: app)))
        XCTAssertFalse(app.buttons["page-family"].exists, "the family is always on screen, so it isn't in the tab bar")
        XCTAssertTrue(app.buttons["page-feed"].isSelected)
        screenshot("ipad-01-nothing-picked", of: app)

        // A player's profile opens on the right; the family stays, with that player highlighted.
        open("sam", in: app)
        XCTAssertTrue(sent.waitForExistence(timeout: wait))
        XCTAssertTrue(isOnScreen(playerTile("riley", in: app)), "the family stays on screen")
        XCTAssertTrue(playerTile("sam", in: app).isSelected)
        XCTAssertLessThan(playerTile("sam", in: app).frame.maxX, sent.frame.minX, "the day sits to the right of the family, not over it")
        screenshot("ipad-02-day-beside-list", of: app)

        // Picking someone else swaps the right-hand side.
        open("riley", in: app)
        XCTAssertTrue(approved.waitForExistence(timeout: wait))
        XCTAssertTrue(playerTile("riley", in: app).isSelected)
        XCTAssertFalse(playerTile("sam", in: app).isSelected)

        // The bonus picker has its own way back, to the day.
        app.buttons["Do a bonus round"].tap()
        XCTAssertTrue(app.buttons["Pick the chores you did"].waitForExistence(timeout: wait))
        goBack(in: app)
        XCTAssertTrue(approved.waitForExistence(timeout: wait))

        // Leaving the profile brings back the pages on the right; the family stays.
        goBack(in: app)
        XCTAssertTrue(until(wait) { self.isOnScreen(app.buttons["page-feed"]) }, "the right-hand pages come back")
        XCTAssertTrue(isOnScreen(playerTile("riley", in: app)))
        XCTAssertFalse(playerTile("riley", in: app).isSelected, "nobody's highlighted with no profile open")

        // Admin is part of Settings, on the right, with the family still on the left.
        unlockAdmin(in: app)
        screenshot("ipad-03-admin-settings", of: app)
        XCTAssertTrue(app.buttons["page-settings"].isSelected)
        XCTAssertTrue(isOnScreen(playerTile("riley", in: app)))

        // Turned sideways it's still two panes on the same screen.
        open("riley", in: app)
        XCTAssertTrue(approved.waitForExistence(timeout: wait))
        XCUIDevice.shared.orientation = .landscapeLeft
        XCTAssertTrue(approved.waitForExistence(timeout: wait))
        XCTAssertTrue(until(wait) { let f = app.windows.firstMatch.frame; return f.width > f.height }, "the app should have turned with the iPad")
        XCTAssertTrue(playerTile("riley", in: app).isSelected)
        XCTAssertLessThan(playerTile("riley", in: app).frame.maxX, approved.frame.minX)
        // The whole screen, not the app's own snapshot, which comes back cropped when sideways.
        let sideways = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
        sideways.name = "ipad-04-landscape"
        sideways.lifetime = .keepAlways
        add(sideways)
        XCUIDevice.shared.orientation = .portrait
    }

    /// Dark, light or glass is picked in settings. Each one redraws the whole app; afterwards the
    /// app still works, starting with the family's tiles. Put back to dark at the end, since the
    /// choice is kept on the phone (and `-resetData` doesn't clear it).
    func testSwitchingAppearanceKeepsTheAppWorking() {
        let app = launch(["-resetData", "-demoFamily"])
        func mode(_ name: String) -> XCUIElement { app.buttons["appearance-\(name)"] }
        /// Taps a mode in settings' Look card and waits for the redrawn app to show it picked.
        func pick(_ name: String) {
            go(to: "settings", in: app)
            reveal(mode(name), in: app)
            mode(name).tap()
            XCTAssertTrue(until(wait) { mode(name).exists && mode(name).isSelected }, "\(name) should be the one picked")
            Thread.sleep(forTimeInterval: 1)   // the whole app redraws
            XCTAssertTrue(until(wait) { app.buttons["page-settings"].exists && app.buttons["page-settings"].isSelected }, "still on settings after redrawing")
        }
        func familyStillWorks(_ name: String) {
            go(to: "family", in: app)
            XCTAssertTrue(until(wait) { self.isOnScreen(self.playerTile("riley", in: app)) }, "the family's tiles are there in \(name)")
            XCTAssertTrue(isOnScreen(playerTile("sam", in: app)))
            screenshot("50-appearance-\(name)", of: app)
        }
        defer {
            // Leave the phone the way it was, even when a check above failed.
            go(to: "settings", in: app)
            if mode("dark").exists, !mode("dark").isSelected { reveal(mode("dark"), in: app); mode("dark").tap() }
        }

        go(to: "settings", in: app)
        reveal(mode("dark"), in: app)
        if !mode("dark").isSelected { mode("dark").tap() }
        XCTAssertTrue(until(wait) { mode("dark").isSelected }, "dark to start with")

        pick("light")
        XCTAssertFalse(mode("dark").isSelected)
        familyStillWorks("light")

        pick("glass")
        XCTAssertFalse(mode("light").isSelected)
        familyStillWorks("glass")

        // A profile still opens, and its day works.
        open("riley", in: app)
        XCTAssertTrue(mainButton(in: app).waitForExistence(timeout: wait))
        XCTAssertEqual(mainButton(in: app).label, "Lock in my card")
    }

    // MARK: Phones

    /// Settings' admin part, unlocked, scrolled to its Phones card.
    private func phonesSection(in app: XCUIApplication) {
        unlockAdmin(in: app)
        adminSection("Phones", in: app)
        let add = app.buttons["Add a phone"]
        reveal(add, in: app)
        // "Add a phone" can stop half under the floating tab bar, where a tap lands on the Feed
        // tab instead (seen on the iPhone 17 Pro runner). Nudge it up clear of the bar.
        let bar = app.buttons["page-feed"]
        for _ in 0..<4 {
            guard let button = try? add.snapshot().frame, let tab = try? bar.snapshot().frame,
                  tab.minY > app.frame.midY, button.maxX > tab.minX, button.minX < tab.maxX,
                  button.maxY > tab.minY - 12 else { break }
            nudgeUp(app)
            Thread.sleep(forTimeInterval: 0.4)
        }
    }

    /// Phones' "Join with a code", then "Scan the code" in the dialog that asks first. On a slow
    /// simulator the tap, right after the card scrolls into view, can be lost and the dialog never
    /// comes (seen on iPhone 16e), so tap again while it hasn't shown up. The dialog's button is
    /// tapped once it has stopped moving.
    private func scanAJoinCode(in app: XCUIApplication) {
        let join = app.buttons["Join with a code"]
        let scan = app.buttons["Scan the code"]
        for _ in 0..<3 where !scan.exists {
            reveal(join, in: app)
            if isOnScreen(join) { join.tap() }
            _ = scan.waitForExistence(timeout: wait / 3)
        }
        tapWhenReady(scan, "the join dialog's Scan the code")
    }

    private func label(startingWith text: String, in app: XCUIApplication) -> XCUIElement {
        app.descendants(matching: .any).matching(NSPredicate(format: "label BEGINSWITH %@", text)).firstMatch
    }

    /// The first "Add a phone" moves the family to the relay (here, the in-memory one) and shows a code.
    func testAddAPhoneShowsACodeAndListsThisPhone() {
        let app = launch(["-resetData", "-demoFamily"])
        phonesSection(in: app)
        XCTAssertTrue(app.buttons["Join with a code"].exists, "a phone that isn't linked can join a family")
        tap(app.buttons["Add a phone"], until: app.staticTexts["Scan this with the other phone's camera, inside DOYOURWORK."], "Add a phone opens its sheet")
        XCTAssertTrue(app.otherElements["joinQR"].waitForExistence(timeout: serverWait), "a QR code to scan")
        XCTAssertTrue(label(startingWith: "Expires in", in: app).exists)
        screenshot("40-add-a-phone", of: app)
        app.buttons["Done"].tap()
        XCTAssertTrue(label(startingWith: "This phone · joined", in: app).waitForExistence(timeout: wait))
        XCTAssertTrue(app.staticTexts["Encrypted sync. Only this family's phones can read what's sent."].exists)
        XCTAssertFalse(app.buttons["Join with a code"].exists, "a phone in the relay doesn't join another family")
    }

    /// Scanning another phone's code swaps this phone's family for that one, through the relay.
    func testJoiningWithACodeLoadsTheOtherPhonesFamily() {
        let app = launch(["-resetData", "-demoFamily", "-scanResult", "seeded"])
        phonesSection(in: app)
        scanAJoinCode(in: app)
        // The other phone's family (jules and kai) replaces the demo one (riley and sam), and the
        // app is back on its pages.
        // page-feed, as on a wide screen the family is a pane of its own with no page button.
        XCTAssertTrue(until(wait) { self.isOnScreen(app.buttons["page-feed"]) }, "the pages should be back once the family has joined")
        go(to: "family", in: app)
        XCTAssertTrue(playerTile("jules", in: app).waitForExistence(timeout: wait))
        XCTAssertTrue(playerTile("kai", in: app).waitForExistence(timeout: wait))
        XCTAssertFalse(playerTile("riley", in: app).exists)
        screenshot("41-joined-family", of: app)
        // Its admin code came with it, and both phones are listed.
        phonesSection(in: app)
        XCTAssertTrue(label(startingWith: "This phone · joined", in: app).waitForExistence(timeout: wait))
        XCTAssertTrue(label(startingWith: "Phone · joined", in: app).exists)
    }

    /// The feed reads as sentences, has what people are doing today and the dares made; the dares
    /// screen is drawn like the rest of the app.
    func testTheFeedTellsWhatEveryoneIsDoingAndDaring() {
        let app = launch(["-resetData", "-demoFamily"])
        // Dares need a linked phone that knows whose it is: link this one, and make it riley's.
        phonesSection(in: app)
        tapOnceThere(app.buttons["Add a phone"])
        tapOnceThere(app.buttons["Done"])
        XCTAssertTrue(label(startingWith: "This phone · joined", in: app).waitForExistence(timeout: wait))
        go(to: "family", in: app)
        // Not the family tile, and not settings' "Whose profile?" tile (choose-), which can still
        // be in the tree off screen: picking that one sends reveal dragging after it.
        let riley = app.buttons.matching(NSPredicate(format: "label == 'riley' AND NOT (identifier BEGINSWITH 'tile-') AND NOT (identifier BEGINSWITH 'choose-')")).firstMatch
        // The family page leaves room for "Whose phone is this?" under the tiles, so it needs no
        // scrolling, but the card can still be coming in. Wait for it: dragging the page that early
        // can land as a tap on the "Add a person" tile, and every drag after goes into its sheet.
        if !until(wait, { self.isOnScreen(riley) }) { reveal(riley, in: app) }
        riley.tap()
        XCTAssertTrue(label(startingWith: "This is riley's phone", in: app).waitForExistence(timeout: wait))

        // sam locks in a card: the feed says what sam is doing.
        open("sam", in: app)
        tapOnceThere(app.buttons["Suggest a card"])
        tap(app.buttons["Lock in my card"], until: app.buttons["Check everything off first"])
        closeProfile(in: app)

        // riley sends a card: the feed says what riley did.
        open("riley", in: app)
        tapOnceThere(app.buttons["Suggest a card"])
        tap(app.buttons["Lock in my card"], until: app.buttons["Check everything off first"])
        tapWhenReady(checkOffEverything(in: app), "Send it off for approval")
        closeProfile(in: app)

        // riley dares sam, from sam's profile: no button of its own in the tab bar, no page of its own.
        XCTAssertFalse(app.buttons["dare"].exists, "no dare button beside the tab bar")
        open("sam", in: app)
        tapOnceThere(app.buttons["dare-person"])
        XCTAssertTrue(app.staticTexts["3 of 3 dares left today"].waitForExistence(timeout: wait), "the profile turns into daring sam")
        XCTAssertFalse(app.buttons["dare-person"].exists, "the header's buttons go while daring")
        let chore = uncheckedChores(in: app).firstMatch
        reveal(chore, in: app)
        let choreName = chore.label
        chore.tap()
        XCTAssertTrue(app.staticTexts["2 of 3 dares left today"].waitForExistence(timeout: wait))
        XCTAssertTrue(label(startingWith: "Your dares on sam today", in: app).waitForExistence(timeout: wait))
        screenshot("60-dares", of: app)
        tapOnceThere(app.buttons["Done"])
        XCTAssertTrue(app.buttons["dare-person"].waitForExistence(timeout: wait), "back to sam's day")
        closeProfile(in: app)

        go(to: "feed", in: app)
        XCTAssertTrue(label(startingWith: "Sam is ", in: app).waitForExistence(timeout: wait), "what sam is doing today, as a sentence")
        XCTAssertTrue(app.descendants(matching: .any).matching(NSPredicate(format: "label CONTAINS ' today.' AND label CONTAINS 'on today' AND label BEGINSWITH 'Sam is '")).firstMatch.exists)
        // What was sent reads in the past tense: "Riley emptied the ... today."
        XCTAssertTrue(app.descendants(matching: .any).matching(NSPredicate(format: "label BEGINSWITH 'Riley ' AND label CONTAINS ' today.' AND label CONTAINS 'waiting'")).firstMatch.exists)
        // Today's dare, as a sentence, kept secret until tomorrow.
        let dare = app.descendants(matching: .any).matching(NSPredicate(format: "label BEGINSWITH 'Riley dared sam to ' AND label CONTAINS 'secret until tomorrow'")).firstMatch
        XCTAssertTrue(dare.exists, "riley's dare on \(choreName) is on the feed")
        screenshot("61-feed-doing", of: app)
    }

    func testACodeFromSomewhereElseIsRefused() {
        let app = launch(["-resetData", "-demoFamily", "-scanResult", "https://example.com"])
        phonesSection(in: app)
        scanAJoinCode(in: app)
        XCTAssertTrue(app.staticTexts["That isn't a DOYOURWORK code."].waitForExistence(timeout: wait))
        app.buttons["Cancel"].tap()
        XCTAssertTrue(app.buttons["Join with a code"].waitForExistence(timeout: wait), "nothing changed")
    }

    /// Deleting the family from the server stops sync for good on this phone and keeps the family.
    func testDeletingTheFamilyFromTheServerKeepsItHere() {
        let app = launch(["-resetData", "-demoFamily"])
        phonesSection(in: app)
        app.buttons["Add a phone"].tap()
        XCTAssertTrue(app.otherElements["joinQR"].waitForExistence(timeout: serverWait))
        app.buttons["Done"].tap()
        app.buttons["Delete this family from the server…"].tap()
        app.buttons["Delete from the server"].tap()
        XCTAssertTrue(label(startingWith: "The family is only on this phone.", in: app).waitForExistence(timeout: serverWait))
        XCTAssertTrue(app.buttons["Join with a code"].exists)
        screenshot("42-deleted-from-server", of: app)
        go(to: "family", in: app)
        XCTAssertTrue(playerTile("riley", in: app).waitForExistence(timeout: wait), "the family stays on this phone")

        // Still on its own after a restart: no sync status on the settings page, nothing sent.
        app.terminate()
        let again = launch()
        go(to: "family", in: again)
        XCTAssertTrue(playerTile("riley", in: again).waitForExistence(timeout: wait))
        go(to: "settings", in: again)
        let onItsOwn = again.staticTexts["Everything here stays on this device. No accounts, nothing sent anywhere."]
        reveal(onItsOwn, in: again)
        XCTAssertFalse(again.staticTexts.matching(NSPredicate(format: "label BEGINSWITH 'Sync:'")).firstMatch.exists)
    }

    /// A new phone joins from the very first screen, before anyone sets it up.
    func testANewPhoneJoinsFromTheFirstScreen() {
        let app = launch(["-resetData", "-scanResult", "seeded"])
        let join = app.buttons["Join a family"]
        XCTAssertTrue(join.waitForExistence(timeout: wait))
        join.tap()
        XCTAssertTrue(playerTile("jules", in: app).waitForExistence(timeout: wait))
        XCTAssertTrue(playerTile("kai", in: app).waitForExistence(timeout: wait))
        XCTAssertFalse(app.buttons["Set up this device"].exists, "the family it joined is already set up")
        unlockAdmin(in: app)
    }

    /// Another phone deletes the family: this one notices on its next pass and keeps what it has.
    func testAPhoneLeftOutOfTheFamilyIsToldAndKeepsItsData() {
        let app = launch(["-resetData", "-demoFamily", "-scanResult", "seeded", "-seededDeletes"])
        phonesSection(in: app)
        scanAJoinCode(in: app)
        // Sync runs every 10 seconds, so the message can come before there's time to look
        // around: wait for it first.
        XCTAssertTrue(app.staticTexts["This phone is no longer in the family's sync. Everything on it stays here."].waitForExistence(timeout: 30))
        tapWhenReady(app.buttons["OK"], "the left-out message's OK")
        go(to: "family", in: app)
        XCTAssertTrue(playerTile("jules", in: app).waitForExistence(timeout: wait), "what it had stays")
        XCTAssertFalse(playerTile("riley", in: app).exists, "the family it joined replaced the demo one")
        phonesSection(in: app)
        XCTAssertTrue(label(startingWith: "The family is only on this phone.", in: app).waitForExistence(timeout: serverWait))
    }
}
