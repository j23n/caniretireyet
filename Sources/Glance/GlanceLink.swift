import Foundation

/// Where tapping a widget or a note goes in the app, as a URL the app opens
/// (`caniretireyet://files`).
public enum GlanceLink: String, Hashable, Sendable, CaseIterable {
    /// Net worth and the answer: Today.
    case today
    /// The answer: the main plan.
    case plan
    /// Files: what's in, and adding more.
    case files
    /// Your year: last year on So far (UI.md, "So far").
    case yourYear = "your-year"
    /// A month's budget: Budget, or in today's design So far.
    case budget
    /// What was paid in cash, to type.
    case cash = "paid-in-cash"

    /// The app's URL scheme (CFBundleURLTypes in App/Config/Info.plist).
    public static let scheme = "caniretireyet"

    public var url: URL {
        var components = URLComponents()
        components.scheme = Self.scheme
        components.host = rawValue
        return components.url!
    }

    /// The link a URL stands for; `nil` for any other URL, such as a file.
    public init?(url: URL) {
        guard let components = URLComponents(url: url, resolvingAgainstBaseURL: false),
              components.scheme?.lowercased() == Self.scheme, let host = components.host?.lowercased()
        else { return nil }
        self.init(stored: host)
    }

    /// The link a stored name stands for: a URL's host, or a note's
    /// `userInfo`. Notes an earlier version scheduled say `check-in`, and
    /// widgets and notes from before Today `overview`.
    public init?(stored name: String) {
        switch name {
        case "overview": self = .today
        case "check-in": self = .files
        default: self.init(rawValue: name)
        }
    }
}
