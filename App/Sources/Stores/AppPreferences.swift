import Foundation
import Glance
import Model
import Observation
import Tracker

/// Settings that belong to this device, not to the library (docs/schema,
/// library.schema.json: "Settings that belong to one device … are stored on that device"). Kept
/// in `UserDefaults`, except whether amounts are hidden right now.
@Observable @MainActor
final class AppPreferences {
    /// Whether prices and exchange rates are fetched.
    var fetchesPrices: Bool {
        didSet { defaults.set(fetchesPrices, forKey: Keys.fetchesPrices) }
    }

    /// Which notes this device shows (UI.md, "Notifications").
    /// This device only, so you aren't told twice.
    var notes: NoteSettings {
        didSet {
            defaults.set(notes.yourYear, forKey: Keys.notesYourYear)
            defaults.set(notes.birthday, forKey: Keys.notesBirthday)
            defaults.set(notes.recordsAnniversary, forKey: Keys.notesRecordsAnniversary)
            defaults.set(notes.planCheckUp, forKey: Keys.notesPlanCheckUp)
        }
    }

    /// Whether Today has offered the yearly notes once
    /// (UI.md, "Today", "Keep your goal in view").
    var notesOffered: Bool {
        didSet { defaults.set(notesOffered, forKey: Keys.notesOffered) }
    }

    /// Whether Today shows how to make the date firmer (UI.md, "Today"):
    /// first launch turns it on, and *Hide This* off. While it's `nil`, as
    /// on another device, it shows while starting estimates are open.
    var showsFirmerDate: Bool? {
        didSet { defaults.set(showsFirmerDate, forKey: Keys.showsFirmerDate) }
    }

    /// The pay and spending first launch put into the plan, as
    /// `PlanDocument.monthFingerprint`: a bank's file is offered in their
    /// place only while the plan still has them (UI.md, "Import").
    var guessedMonth: String? {
        didSet { defaults.set(guessedMonth, forKey: Keys.guessedMonth) }
    }

    /// How far ahead charts show a plan's projection: Today's net
    /// worth with *Future* on, and the plan's "Your money over time"
    /// (UI.md, "Charts"). Retirement and 10 years after it until changed,
    /// or when the stored choice is no longer offered.
    var futureHorizon: FutureHorizon {
        didSet { defaults.set(futureHorizon.rawValue, forKey: Keys.futureHorizon) }
    }

    /// Whether the Mac's menu bar shows the day you can stop (UI.md, "The
    /// menu bar item"), off until it's turned on in Settings.
    var showsMenuBarItem: Bool {
        didSet { defaults.set(showsMenuBarItem, forKey: Keys.showsMenuBarItem) }
    }

    // MARK: Hiding amounts (UI.md, "Privacy")

    /// Whether amounts are hidden right now: what the eye button and ⌘⇧H
    /// toggle. `appEnvironment` redacts each scene for `.privacy` while it's
    /// on, so amounts show as placeholders while charts keep their shape.
    /// Not kept: each launch starts from ``hideAmountsOnLaunch``.
    var hidesAmounts: Bool

    /// Whether amounts start hidden when the app launches.
    var hideAmountsOnLaunch: Bool {
        didSet { defaults.set(hideAmountsOnLaunch, forKey: Keys.hideAmountsOnLaunch) }
    }

    /// Whether the app covers its content while it isn't active (the app
    /// switcher, a notification pulled down).
    var hideInAppSwitcher: Bool {
        didSet { defaults.set(hideInAppSwitcher, forKey: Keys.hideInAppSwitcher) }
    }

    /// Whether the app asks for Face ID, Touch ID or the device's passcode
    /// each time it's opened (``AppLock``), off until it's turned on.
    var asksToOpen: Bool {
        didSet { defaults.set(asksToOpen, forKey: Keys.asksToOpen) }
    }

    /// Sync's screens keep what this device's person answered there too.
    @ObservationIgnored let defaults: UserDefaults

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
        fetchesPrices = defaults.object(forKey: Keys.fetchesPrices) as? Bool ?? true
        futureHorizon = FutureHorizon(stored: defaults.string(forKey: Keys.futureHorizon))
        notes = NoteSettings(
            // Until it's set, it's on for who had the monthly note of earlier versions.
            yourYear: defaults.object(forKey: Keys.notesYourYear) as? Bool ?? defaults.bool(forKey: Keys.monthlyNote),
            birthday: defaults.bool(forKey: Keys.notesBirthday),
            recordsAnniversary: defaults.bool(forKey: Keys.notesRecordsAnniversary),
            planCheckUp: defaults.bool(forKey: Keys.notesPlanCheckUp))
        notesOffered = defaults.bool(forKey: Keys.notesOffered)
        showsFirmerDate = defaults.object(forKey: Keys.showsFirmerDate) as? Bool
        guessedMonth = defaults.string(forKey: Keys.guessedMonth)
        showsMenuBarItem = defaults.bool(forKey: Keys.showsMenuBarItem)
        hideAmountsOnLaunch = defaults.bool(forKey: Keys.hideAmountsOnLaunch)
        hideInAppSwitcher = defaults.bool(forKey: Keys.hideInAppSwitcher)
        asksToOpen = defaults.bool(forKey: Keys.asksToOpen)
        hidesAmounts = defaults.bool(forKey: Keys.hideAmountsOnLaunch)
    }

    func toggleHidesAmounts() {
        hidesAmounts.toggle()
    }

    private enum Keys {
        static let fetchesPrices = "fetchPricesOnCheckIn"
        static let monthlyNote = "checkInReminder.enabled"
        static let notesYourYear = "notes.yourYear"
        static let notesBirthday = "notes.birthday"
        static let notesRecordsAnniversary = "notes.recordsAnniversary"
        static let notesPlanCheckUp = "notes.planCheckUp"
        static let notesOffered = "notes.offered"
        static let showsFirmerDate = "today.showsFirmerDate"
        static let guessedMonth = "plan.guessedMonth"
        static let futureHorizon = "charts.futureHorizon"
        static let showsMenuBarItem = "menuBar.shows"
        static let hideAmountsOnLaunch = "privacy.hideAmountsOnLaunch"
        static let hideInAppSwitcher = "privacy.hideInAppSwitcher"
        static let asksToOpen = "privacy.asksToOpen"
    }
}
