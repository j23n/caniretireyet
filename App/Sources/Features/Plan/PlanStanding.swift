import Model
import Planner
import SwiftUI

// Whether you're ahead of, on or behind plan, as the screens say it and
// color it (UI.md, "The year"; PROGRESS.md, "On track").

extension BaselineStanding {
    /// "Ahead of plan", "On plan", "Behind plan".
    var label: String {
        switch self {
        case .ahead: "Ahead of plan"
        case .onPlan: "On plan"
        case .behind: "Behind plan"
        }
    }

    /// "Ahead", "On plan", "Behind": short, for Today's *On track?*,
    /// where VoiceOver reads ``label``.
    var shortLabel: String {
        switch self {
        case .ahead: "Ahead"
        case .onPlan: "On plan"
        case .behind: "Behind"
        }
    }

    /// "Ahead of plan.", "On plan.", "Behind plan."
    var title: String { label + "." }

    /// Only behind is a warning.
    var isWarning: Bool { self == .behind }

    /// Orange behind plan, the only warning; green ahead and on plan.
    var color: Color { isWarning ? Palette.orangeStroke : Palette.positive }

    /// The tint behind ``color``, as on the plan's progress pill.
    var tint: Color { isWarning ? Palette.orange : Palette.positive }

    /// The color of "ahead of" and "behind" January's plan: ``color``, but
    /// plain when the money is a little under the plan's median and still on
    /// plan, since "behind" isn't good news and nothing to act on either.
    static func color(of position: PlanBaselineComparison.Position) -> Color {
        position.standing == .onPlan && position.gap.rounded(scale: 0) < 0 ? Palette.ink : position.standing.color
    }
}
