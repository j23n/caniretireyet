import Glance
import Model
import SwiftUI
import WidgetKit

/// A way to type what was paid in cash, before it's forgotten (UI.md,
/// "Widgets"). It shows nothing of yours.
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
        VStack(alignment: .leading, spacing: 0) {
            WidgetLabel(title: "Cash", systemImage: "banknote")
            Text("Paid something in cash?")
                .font(.headline)
                .foregroundStyle(Palette.ink)
                .minimumScaleFactor(0.8)
                .padding(.top, 8)
            Spacer(minLength: 6)
            // The whole widget opens the form; this says so.
            Text("Add it")
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(.white)
                .frame(maxWidth: .infinity, minHeight: 40)
                .background(Capsule().fill(Palette.accent))
                .widgetAccentable()
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .cardBackground()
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
