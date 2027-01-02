import XCTest

/// Taps through adding files in the running app, as a person does: a first
/// launch, the system's file picker, what the page asks, Undo, and the same
/// library after the app was quit (App/README.md, "Tapping through").
///
/// The app runs in a test profile of its own, with made-up files
/// (`PreviewFiles`), so it never opens anyone's library. Each step keeps a
/// picture in `SCREENSHOTS_DIR`.
final class AddFilesTapTests: XCTestCase {
    @MainActor private lazy var app = XCUIApplication()
    private var steps = 0

    override func setUp() async throws {
        continueAfterFailure = false
    }

    @MainActor
    func testFirstLaunchThenAddingFiles() throws {
        let files = try writeFiles()
        let profile = "taps-\(Int(Date().timeIntervalSince1970))"
        app.launchArguments = ["-testProfile", profile, "-AppleLanguages", "(en)", "-AppleLocale", "en_US",
                               "-ApplePersistenceIgnoreState", "YES"]
        app.launch()
        #if os(macOS)
        app.activate()
        #endif

        try firstLaunch()
        try addFiles(files)
        try whatThePageAsks()
        try undo()
        try staysAfterQuitting()
        try addingTheSameAgain(files)
    }

    // MARK: First launch

    @MainActor
    private func firstLaunch() throws {
        tap(app.buttons["Get Started"])
        keep("welcome-done")
        choose("30", in: "Your age")
        for (field, amount) in [("Take-home pay a month", "6100"), ("Spending a month", "4300"),
                                ("Cash and savings", "40000"), ("Investments", "60000")] {
            type(amount, into: field)
        }
        #if os(iOS)
        let done = app.toolbars.buttons["Done"]
        if done.exists { done.tap() }
        #endif
        keep("numbers")
        tap(app.buttons["Continue"])
        let open = app.buttons["Open Last Monday"]
        XCTAssert(open.waitForExistence(timeout: 120), tree())
        keep("first-answer")
        tap(open)
    }

    // MARK: Adding

    @MainActor
    private func addFiles(_ files: [URL]) throws {
        let add = app.buttons["today.addFiles"]
        if !add.waitForExistence(timeout: 30) { XCTFail(tree()) }
        keep("today")
        tap(add)
        try pick(files)
        let notice = app.descendants(matching: .any)["files.notice"]
        XCTAssert(notice.waitForExistence(timeout: 60), tree())
        keep("added")
    }

    /// The checking account's and the broker's files say what they are and
    /// start their accounts, whatever order the picker returns them in. The
    /// one whose name says nothing asks.
    @MainActor
    private func whatThePageAsks() throws {
        let card = app.buttons.matching(Self.named("Which account is this?"))
        var asked = 0
        while card.firstMatch.waitForExistence(timeout: 5), asked < 4 {
            asked += 1
            XCTAssert(card.firstMatch.label.contains("export-2.csv"), tree())
            tap(card.firstMatch)
            let new = app.buttons["New Account…"]
            XCTAssert(new.waitForExistence(timeout: 20), tree())
            keep("which-account-\(asked)")
            tap(new)
            let add = app.buttons["Add"]
            XCTAssert(add.waitForExistence(timeout: 20), tree())
            keep("new-account-\(asked)")
            tap(add)
            wait(2)
            keep("filed-\(asked)")
        }
        XCTAssertEqual(asked, 1, tree())
    }

    @MainActor
    private func undo() throws {
        let row = app.descendants(matching: .any).matching(NSPredicate(format: "identifier BEGINSWITH 'files.row.'"))
        XCTAssert(row.firstMatch.waitForExistence(timeout: 20), tree())
        let before = row.count
        // A round number of first launch has no files, so it opens its value instead.
        tap(row.matching(Self.named("Checking")).firstMatch)
        let remove = app.buttons["Remove"].firstMatch
        XCTAssert(remove.waitForExistence(timeout: 20), tree())
        keep("account-files")
        tap(remove)
        wait(2)
        keep("removed")
        if app.buttons["Close"].exists { tap(app.buttons["Close"]) }
        tap(app.buttons["Undo"])
        wait(2)
        keep("undone")
        XCTAssertEqual(row.count, before, tree())
    }

    @MainActor
    private func staysAfterQuitting() throws {
        let row = app.descendants(matching: .any).matching(NSPredicate(format: "identifier BEGINSWITH 'files.row.'"))
        let before = row.count
        app.terminate()
        app.launch()
        let card = app.buttons["today.files"]
        if !card.waitForExistence(timeout: 60) { XCTFail(tree()) }
        keep("today-after")
        tap(card)
        XCTAssert(row.firstMatch.waitForExistence(timeout: 20), tree())
        keep("files-after")
        XCTAssertEqual(row.count, before, tree())
    }

    @MainActor
    private func addingTheSameAgain(_ files: [URL]) throws {
        tap(app.buttons["files.add"])
        try pick(files)
        XCTAssert(app.staticTexts["Already here. Nothing changed."].waitForExistence(timeout: 60), tree())
        keep("same-again")
    }

    // MARK: The system's file picker

    /// Puts the made-up files where the picker finds them: *On My iPhone* of
    /// a simulator, and a folder of their own on the Mac.
    private func writeFiles() throws -> [URL] {
        #if os(macOS)
        let folder = URL(fileURLWithPath: "/private/tmp/last-monday-taps", isDirectory: true)
        #else
        let folder = try onMyIPhone()
        #endif
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        return try PreviewFiles.all.map { file in
            let url = folder.appendingPathComponent(file.name)
            try Data(file.text.utf8).write(to: url)
            return url
        }
    }

    #if os(iOS)
    private func onMyIPhone() throws -> URL {
        let data = try XCTUnwrap(ProcessInfo.processInfo.environment["SIMULATOR_SHARED_RESOURCES_DIRECTORY"])
        let groups = URL(fileURLWithPath: data).appendingPathComponent("Containers/Shared/AppGroup")
        for group in try FileManager.default.contentsOfDirectory(at: groups, includingPropertiesForKeys: nil) {
            let plist = group.appendingPathComponent(".com.apple.mobile_container_manager.metadata.plist")
            guard let known = NSDictionary(contentsOf: plist),
                  known["MCMMetadataIdentifier"] as? String == "group.com.apple.FileProvider.LocalStorage" else { continue }
            return group.appendingPathComponent("File Provider Storage")
        }
        throw XCTSkip("This simulator has no On My iPhone.")
    }
    #endif

    @MainActor
    private func pick(_ files: [URL]) throws {
        #if os(macOS)
        let panel = app.dialogs.firstMatch.exists ? app.dialogs.firstMatch : app.sheets.firstMatch
        XCTAssert(panel.waitForExistence(timeout: 20), tree())
        app.typeKey("g", modifierFlags: [.command, .shift])
        wait(1)
        // A file's path opens its folder, where there's nothing else to select.
        app.typeText(files[0].path)
        wait(1)
        app.typeKey(.return, modifierFlags: [])
        wait(2)
        app.typeKey("a", modifierFlags: .command)
        wait(1)
        for file in files {
            XCTAssert(panel.descendants(matching: .any)[file.lastPathComponent].firstMatch.exists, tree())
        }
        keep("picker")
        app.typeKey(.return, modifierFlags: [])
        #else
        wait(4)
        keep("picker-opens")
        let first = cell(files[0])
        if !first.waitForExistence(timeout: 5) {
            let browse = app.buttons["Browse"].firstMatch
            if browse.exists { browse.tap(); wait(2) }
            let place = app.cells.matching(NSPredicate(format: "label CONTAINS 'On My iPhone'")).firstMatch
            if place.waitForExistence(timeout: 5) { place.tap(); wait(2) }
        }
        XCTAssert(first.waitForExistence(timeout: 10), tree())
        for file in files { cell(file).tap() }
        keep("picker")
        tap(app.buttons["Open"].firstMatch)
        #endif
    }

    @MainActor
    private func cell(_ file: URL) -> XCUIElement {
        let name = file.deletingPathExtension().lastPathComponent
        return app.cells.matching(NSPredicate(format: "label BEGINSWITH %@", name)).firstMatch
    }

    // MARK: Steps

    @MainActor
    private func tap(_ element: XCUIElement, line: UInt = #line) {
        if !element.waitForExistence(timeout: 20) {
            keep("missing")
            XCTFail("\(element) isn't there.\n\(tree())", line: line)
        }
        #if os(macOS)
        element.click()
        #else
        element.tap()
        #endif
    }

    @MainActor
    private func choose(_ item: String, in menu: String) {
        #if os(macOS)
        tap(app.menuButtons[menu].firstMatch)
        tap(app.menuItems[item].firstMatch)
        #else
        tap(app.buttons.matching(NSPredicate(format: "label BEGINSWITH %@", menu)).firstMatch)
        tap(app.buttons[item].firstMatch)
        #endif
    }

    @MainActor
    private func type(_ text: String, into field: String) {
        let field = app.textFields[field].firstMatch
        tap(field)
        field.typeText(text)
    }

    /// What starts with `name`, which the Mac has as a button's title.
    private static func named(_ name: String) -> NSPredicate {
        NSPredicate(format: "label BEGINSWITH %@ OR title BEGINSWITH %@", name, name)
    }

    private func wait(_ seconds: TimeInterval) {
        RunLoop.current.run(until: Date().addingTimeInterval(seconds))
    }

    /// What's on screen, for a failure's message.
    @MainActor
    private func tree() -> String { String(app.debugDescription.prefix(20_000)) }

    /// Keeps a picture of the screen.
    @MainActor
    private func keep(_ name: String) {
        steps += 1
        // What just opened or closed is still moving.
        wait(1)
        guard let folder = ProcessInfo.processInfo.environment["SCREENSHOTS_DIR"] else { return }
        #if os(macOS)
        // The window's part of the screen: what's around it can be someone's own.
        let device = "mac", picture = app.windows.firstMatch.screenshot()
        #else
        let device = "iphone", picture = XCUIScreen.main.screenshot()
        #endif
        let file = "\(device)-taps-\(String(format: "%02d", steps))-\(name).png"
        try? FileManager.default.createDirectory(atPath: folder, withIntermediateDirectories: true)
        try? picture.pngRepresentation.write(to: URL(fileURLWithPath: folder).appendingPathComponent(file))
    }
}
