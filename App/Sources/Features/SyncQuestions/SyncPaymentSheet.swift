import DeviceSync
import Model
import SwiftUI
import Tracker

/// *Is this the same payment?*: two lines of a month that doesn't add up,
/// which it would without one of them.
struct SyncPaymentSheet: View {
    let payment: RepeatedPayment

    @Environment(EncryptedSyncStore.self) private var sync
    @Environment(LibraryStore.self) private var library
    @Environment(AppNavigation.self) private var navigation
    @Environment(\.dismiss) private var dismiss
    @Environment(\.locale) private var locale
    @State private var errorMessage: String?

    var body: some View {
        let text = SyncQuestionText(library: library.library, locale: locale)
        let shape = RoundedRectangle(cornerRadius: Metrics.tileRadius, style: .continuous)
        SyncSheetLayout(title: "Is this the same payment?", explanation: AmountSentence(text.explanation(payment)), errorMessage: errorMessage) {
            VStack(alignment: .leading, spacing: Metrics.m) {
                row(payment.kept, text)
                Divider()
                row(payment.repeated, text)
            }
            .padding(Metrics.l)
            .overlay { shape.strokeBorder(Palette.border, lineWidth: 2) }
            Label {
                AmountSentenceText(text.countedOnce(payment))
                    .fixedSize(horizontal: false, vertical: true)
            } icon: {
                Image(systemName: "checkmark.circle.fill")
                    .foregroundStyle(Palette.good)
            }
            .padding(Metrics.m)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(Palette.good.opacity(0.12), in: shape)
            Text(text.consequence(payment))
                .font(.app(.subheadline))
                .foregroundStyle(Palette.secondaryInk)
                .fixedSize(horizontal: false, vertical: true)
        } buttons: {
            Button(action: countOnce) { SyncSheetButtonLabel("Same Payment, Count It Once") }
                .buttonStyle(.borderedProminent)
                .controlSize(.large)
                .keyboardShortcut(.defaultAction)
                .disabled(!library.canEdit)
            Button("Two Payments, See All Lines", action: countBoth)
                .disabled(!library.canEdit)
            #if os(macOS)
            Button("Decide Later") { dismiss() }
                .keyboardShortcut(.cancelAction)
            #endif
        }
        #if os(macOS)
        .frame(width: 440)
        .frame(minHeight: 480)
        #endif
    }

    private func row(_ line: BankLine, _ text: SyncQuestionText) -> some View {
        HStack(spacing: Metrics.m) {
            VStack(alignment: .leading, spacing: 2) {
                Text(line.text.isEmpty ? "Line" : line.text)
                    .font(.app(.headline))
                Group {
                    Text(text.day(line.date))
                    if let imported = text.imported(line) { Text(imported) }
                }
                .font(.app(.subheadline))
                .foregroundStyle(Palette.secondaryInk)
            }
            .privacySensitiveInFeedback()
            Spacer(minLength: Metrics.s)
            AmountText(line.amount, currency: library.library.accounts[line.account]?.currency, precision: .cents)
                .fontWeight(.semibold)
        }
        .accessibilityElement(children: .combine)
    }

    private func countOnce() {
        do {
            try sync.countOnce(payment)
            dismiss()
        } catch { errorMessage = LibraryStore.describe(error) }
    }

    private func countBoth() {
        do {
            try sync.countBoth(payment)
            dismiss()
            if let through = payment.stretch.through { navigation.showMonth(MonthRoute(account: payment.account, through: through)) }
        } catch { errorMessage = LibraryStore.describe(error) }
    }
}
