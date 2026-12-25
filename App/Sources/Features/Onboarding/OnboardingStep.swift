import Foundation

/// A step of first launch (UI.md, "Empty states and first launch"), in
/// order. `OnboardingScreen` shows them.
enum OnboardingStep: String, CaseIterable, Sendable {
    /// Starting here, or joining the library on another device.
    case welcome
    /// One page of sentences to fill in, under the date they make.
    case numbers
    /// The first answer, on the library *Continue* created.
    case answer

    /// Whether the step comes once *Continue* has created the library.
    var comesAfterCreating: Bool { self == .answer }

    /// The step after this one; `nil` after the last.
    var next: OnboardingStep? {
        switch self {
        case .welcome: .numbers
        case .numbers: .answer
        case .answer: nil
        }
    }
}
