import Model
import Planner
import SwiftUI

/// The parts of a life next to each other, by who pays for them, each as
/// wide as it's long: "Work 13 years", "Your money 15 years".
struct LifeStrip: View {
    let stages: [PlanLife.Stage]

    var body: some View {
        GeometryReader { proxy in
            let days = stages.map { max(1, CGFloat($0.from.days(to: $0.until))) }
            let width = max(0, proxy.size.width - 2 * CGFloat(max(0, stages.count - 1)))
            HStack(spacing: 2) {
                ForEach(Array(zip(stages, days)), id: \.0.id) { stage, length in
                    part(stage, width: width * length / days.reduce(0, +))
                }
            }
        }
        .frame(height: 40)
        .clipShape(RoundedRectangle(cornerRadius: Metrics.tileRadius, style: .continuous))
        // Its words have to fit in a part of the width.
        .dynamicTypeSize(...DynamicTypeSize.xxLarge)
        .privacySensitiveInFeedback()
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text(verbatim: LifeWords.strip(stages)))
    }

    private func part(_ stage: PlanLife.Stage, width: CGFloat) -> some View {
        let tint = stage.payer.tint
        return ViewThatFits(in: .horizontal) {
            VStack(alignment: .leading, spacing: 0) {
                Text(verbatim: LifeWords.payer(stage.payer)).fontWeight(.semibold)
                Text(verbatim: LifeWords.length(stage))
            }
            Text(verbatim: "\(stage.years)").fontWeight(.semibold)
            Color.clear
        }
        .font(.app(.caption))
        .lineLimit(1)
        .foregroundStyle(tint.ink)
        .padding(.horizontal, width > 24 ? Metrics.s : 0)
        .frame(width: width, height: 40, alignment: .leading)
        .background(tint.surface)
    }
}

extension PlanLife.Payer {
    /// The color of its part.
    var tint: CategoryTint {
        switch self {
        case .work: .neutral
        case .savings: CategoryTint(.orange)
        case .pensions: CategoryTint(.violet)
        }
    }
}

/// The words of ``LifeStrip``.
enum LifeWords {
    static func payer(_ payer: PlanLife.Payer) -> String {
        switch payer {
        case .work: "Work"
        case .savings: "Your money"
        case .pensions: "Pension too"
        }
    }

    /// "13 years".
    static func length(_ stage: PlanLife.Stage) -> String {
        stage.years < 1 ? "less than a year" : Wording.count(stage.years, "year")
    }

    /// The strip for VoiceOver: "17 years of work, 12 years on your money, 28 years with pensions".
    static func strip(_ stages: [PlanLife.Stage]) -> String {
        stages.map { stage in
            let payer = switch stage.payer {
            case .work: "of work"
            case .savings: "on your money"
            case .pensions: "with pensions"
            }
            return "\(length(stage)) \(payer)"
        }.joined(separator: ", ")
    }
}
