import Foundation
import Importer
import Model
import SwiftUI

/// The statements' days before the library's first check-in (UI.md, "Add
/// past statements"): how often past check-ins are added there, monthly,
/// quarterly or once per file, and what that adds.
struct ImportFirstCheckInCard: View {
    let model: ImportController

    var body: some View {
        if let first = model.flow.firstCheckIn {
            VStack(alignment: .leading, spacing: Metrics.s) {
                HStack(alignment: .center, spacing: Metrics.l) {
                    VStack(alignment: .leading, spacing: 2) {
                        Text(Self.title(first))
                            .font(.app(.headline))
                            .privacySensitiveInFeedback()
                        Text("How often should past check-ins be added?")
                            .foregroundStyle(Palette.secondaryInk)
                    }
                    Spacer(minLength: Metrics.s)
                    ImportFirstCheckInPicker(model: model, first: first)
                        .fixedSize()
                }
                Text(verbatim: first.note)
                    .foregroundStyle(Palette.secondaryInk)
                    .fixedSize(horizontal: false, vertical: true)
                if !first.before.isEmpty {
                    ImportCheckInChecks(checks: first.before)
                }
                if !first.after.isEmpty || !first.added.isEmpty {
                    Divider()
                        .padding(.vertical, Metrics.xs)
                    Text("After your first check-in")
                        .font(.app(.headline))
                    ImportAfterFirstCheckIn(first: first)
                }
            }
            .padding(Metrics.l)
            .background(Palette.card, in: RoundedRectangle(cornerRadius: 10, style: .continuous))
            .overlay {
                RoundedRectangle(cornerRadius: 10, style: .continuous)
                    .strokeBorder(Palette.border, lineWidth: 0.5)
            }
        }
    }

    /// "Before your first check-in (Jan 2024 – Jan 2026)", or "No
    /// check-ins yet" without one.
    static func title(_ first: ImportFirstCheckIn, locale: Locale = .current) -> String {
        guard let firstCheckIn = first.firstCheckIn else { return "No check-ins yet" }
        let from = first.from.dateValue.formatted(.dateTime.month(.abbreviated).year().locale(locale))
        let through = firstCheckIn.dateValue.formatted(.dateTime.month(.abbreviated).year().locale(locale))
        return "Before your first check-in (\(from) – \(through))"
    }
}

/// The check-ins the files add, a row each, with how many lines lead to
/// it and whether they add up; then how many do.
private struct ImportCheckInChecks: View {
    let checks: [ImportCheckInCheck]

    @Environment(\.locale) private var locale

    var body: some View {
        VStack(alignment: .leading, spacing: Metrics.xs) {
            ForEach(checks) { check in
                HStack(spacing: Metrics.s) {
                    Image(systemName: check.off == nil ? "checkmark.circle.fill" : "exclamationmark.triangle.fill")
                        .foregroundStyle(check.off == nil ? Palette.good : Palette.warning)
                        .accessibilityHidden(true)
                    Text(verbatim: check.title(locale: locale))
                        .frame(minWidth: 80, alignment: .leading)
                        .privacySensitiveInFeedback()
                    AmountSentenceText(check.status(locale: locale))
                        .foregroundStyle(check.off == nil ? Palette.secondaryInk : Palette.warning)
                    Spacer(minLength: 0)
                }
                .font(.app(.subheadline))
                .accessibilityElement(children: .combine)
            }
            if let summary = ImportCheckInCheck.summary(checks, locale: locale) {
                AmountSentenceText(summary)
                    .font(.app(.subheadline).weight(.semibold))
                    .padding(.top, Metrics.xs)
            }
        }
    }
}

/// From the library's first check-in on: its check-ins the files reach,
/// which stay as they are while the lines fill them in, and how many add
/// up; then the check-ins the files add there, a row each.
struct ImportAfterFirstCheckIn: View {
    let first: ImportFirstCheckIn

    @Environment(\.locale) private var locale

    var body: some View {
        VStack(alignment: .leading, spacing: Metrics.xs) {
            if !first.after.isEmpty {
                Text(verbatim: first.afterNote(locale: locale))
                    .foregroundStyle(Palette.secondaryInk)
                    .fixedSize(horizontal: false, vertical: true)
                    .privacySensitiveInFeedback()
                if let summary = ImportCheckInCheck.summary(first.after, locale: locale) {
                    AmountSentenceText(summary)
                        .foregroundStyle(first.after.contains { $0.off != nil } ? Palette.warning : Palette.good)
                }
            }
            if !first.added.isEmpty {
                Text(verbatim: first.addedNote(locale: locale))
                    .foregroundStyle(Palette.secondaryInk)
                    .fixedSize(horizontal: false, vertical: true)
                    .privacySensitiveInFeedback()
                    .padding(.top, first.after.isEmpty ? 0 : Metrics.xs)
                ImportCheckInChecks(checks: first.added)
            }
        }
    }
}

/// Monthly | Quarterly | Once per File: segments on the Mac and iPad; on
/// iPhone one row, "Past check-ins  Quarterly ›", with the choices behind
/// it.
struct ImportFirstCheckInPicker: View {
    let model: ImportController
    let first: ImportFirstCheckIn
    var isRow = false

    var body: some View {
        if isRow {
            picker
                #if os(iOS)
                .pickerStyle(.navigationLink)
                #else
                .pickerStyle(.menu)
                #endif
        } else {
            picker
                .pickerStyle(.segmented)
                .labelsHidden()
        }
    }

    private var picker: some View {
        Picker("Past check-ins", selection: Binding(get: { first.ends }, set: { ends in
            model.flow.setFirstCheckInEnds(ends)
        })) {
            Text("Monthly").tag(StatementCheckIns.Ends.months)
            Text("Quarterly").tag(StatementCheckIns.Ends.quarters)
            Text("Once per File").tag(StatementCheckIns.Ends.never)
        }
        .disabled(model.isWorking)
    }
}
