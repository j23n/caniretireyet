import Glance
import Model
import SwiftUI
import WidgetKit

/// A way to type what was paid in cash, before it's forgotten (UI.md,
/// "Widgets of the new design"). It shows nothing of yours.
struct CashWidget: Widget {
    static let kind = "PaidInCash"

    var body: some WidgetConfiguration {
        glance(kind: Self.kind, name: "Paid in cash", description: "Type what you paid in cash.",
               families: [.small, .circular], link: .cash) { entry, family in
            if family == .circular {
                CashCircular()
            } else {
                CashSmall(entry: entry)
            }
        }
    }
}

struct CashSmall: View {
    var entry: GlanceEntry

    var body: some View {
        let tint = BlockTint(CategoryColor.yellow)
        VStack(alignment: .leading, spacing: 0) {
            Text(verbatim: AmountFormat.banknotes(entry.snapshot?.currency ?? .eur))
                .font(.largeTitle)
                .accessibilityHidden(true)
            Spacer(minLength: 0)
            Text("Paid something in cash?")
                .font(.headline)
                .minimumScaleFactor(0.8)
        }
        .foregroundStyle(tint.ink)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .containerBackground(for: .widget) { tint.surface }
    }
}

struct CashCircular: View {
    var body: some View {
        ZStack {
            AccessoryWidgetBackground()
            Image(systemName: "banknote")
                .font(.title2)
                .widgetAccentable()
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Paid in cash")
        .clearBackground()
    }
}
