@testable import CanIRetireYet
import Foundation
import Testing

/// *Ask for Face ID when the app opens* (UI.md, "The app's lock"), with the device's answer
/// made up.
@MainActor
struct AppLockTests {
    /// Answers in turn, then "no", and counts the questions.
    @MainActor
    private final class Device {
        var answers: [AppLock.Answer]
        var asked = 0

        init(_ answers: [AppLock.Answer]) { self.answers = answers }

        func answer() -> AppLock.Answer {
            asked += 1
            return answers.isEmpty ? .refused : answers.removeFirst()
        }
    }

    /// Settings of their own, gone after `body`.
    private func withPreferences(asks: Bool, _ body: (AppPreferences) async throws -> Void) async throws {
        let suite = "app-lock-tests-\(UUID().uuidString)"
        let defaults = try #require(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }
        let preferences = AppPreferences(defaults: defaults)
        #expect(!preferences.asksToOpen)
        if asks { preferences.asksToOpen = true }
        #expect(AppPreferences(defaults: defaults).asksToOpen == asks)
        try await body(preferences)
    }

    @Test func offItNeverLocks() async throws {
        try await withPreferences(asks: false) { preferences in
            let device = Device([])
            let lock = AppLock(preferences: preferences) { _ in device.answer() }
            #expect(!lock.isLocked && !lock.isClosed)
            lock.wentAway()
            await lock.becameActive()
            #expect(!lock.isLocked && device.asked == 0)
        }
    }

    /// The switcher's own setting covers the app, and on iPhone and iPad so
    /// does the lock. The Mac has no app switcher to hide from.
    @Test(arguments: [(false, false), (true, false), (false, true), (true, true)])
    func itCoversTheAppInTheSwitcher(hides: Bool, asks: Bool) async throws {
        try await withPreferences(asks: asks) { preferences in
            preferences.hideInAppSwitcher = hides
            let lock = AppLock(preferences: preferences) { _ in .refused }
            #if os(iOS)
            #expect(lock.coversInAppSwitcher == (hides || asks))
            #else
            #expect(lock.coversInAppSwitcher == hides)
            #endif
        }
    }

    /// After a "no" only *Open* asks again: the question itself makes the
    /// app inactive and active.
    @Test func itAsksOnceOnItsOwn() async throws {
        try await withPreferences(asks: true) { preferences in
            let device = Device([.refused, .passed])
            let lock = AppLock(preferences: preferences) { _ in device.answer() }
            #expect(lock.isLocked && lock.isClosed)
            await lock.becameActive()
            await lock.becameActive()
            #expect(lock.isLocked && lock.isClosed && device.asked == 1)
            await lock.open()
            #expect(!lock.isLocked && !lock.isClosed && device.asked == 2)
        }
    }

    /// Back from the background it asks again, over the screens as they were.
    @Test func itLocksEachTimeTheAppGoesAway() async throws {
        try await withPreferences(asks: true) { preferences in
            let device = Device([.passed, .passed])
            let lock = AppLock(preferences: preferences) { _ in device.answer() }
            await lock.becameActive()
            #expect(!lock.isLocked)
            lock.wentAway()
            #expect(lock.isLocked && !lock.isClosed)
            await lock.becameActive()
            #expect(!lock.isLocked && device.asked == 2)
        }
    }

    /// Leaving during the question cancels it. When that answer comes only
    /// after the app is back, it asks again.
    @Test func itAsksAgainAfterLeavingDuringTheQuestion() async throws {
        try await withPreferences(asks: true) { preferences in
            var lock: AppLock?
            var asked = 0
            let made = AppLock(preferences: preferences) { _ in
                asked += 1
                guard asked == 1 else { return .passed }
                lock?.wentAway()
                await lock?.becameActive()
                return .refused
            }
            lock = made
            await made.becameActive()
            #expect(!made.isLocked && asked == 2)
        }
    }

    @Test func turningItOnAsksFirst() async throws {
        try await withPreferences(asks: false) { preferences in
            let device = Device([.refused, .unavailable, .passed])
            let lock = AppLock(preferences: preferences) { _ in device.answer() }
            await lock.turn(on: true)
            #expect(!lock.asks && !lock.needsPasscode)
            await lock.turn(on: true)
            #expect(!lock.asks && lock.needsPasscode)
            await lock.turn(on: true)
            #expect(lock.asks && !lock.needsPasscode && !lock.isLocked)
            await lock.turn(on: false)
            #expect(!lock.asks && device.asked == 3)
        }
    }

    /// Someone who removed the device's passcode can still open the app.
    @Test func withoutAPasscodeItOpens() async throws {
        try await withPreferences(asks: true) { preferences in
            let lock = AppLock(preferences: preferences) { _ in .unavailable }
            await lock.becameActive()
            #expect(!lock.isLocked)
        }
    }

    @Test func theSettingIsNamedAfterWhatTheDeviceAsksFor() {
        #expect(LockMethod.face.title == "Ask for Face ID when the app opens")
        #expect(LockMethod.finger.title == "Ask for Touch ID when the app opens")
        #expect(Set(LockMethod.allCases.map(\.title)).count == LockMethod.allCases.count)
    }
}
