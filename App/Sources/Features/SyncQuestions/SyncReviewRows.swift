import DeviceSync
import Model
import SwiftUI
import Tracker

/// Says that the last answer counts, with *Undo*, or that another one came
/// first, until it's put away.
struct SyncChoiceBanner: View {
    /// Shows only answers about this account.
    var account: AccountID?

    @Environment(EncryptedSyncStore.self) private var sync
    @Environment(LibraryStore.self) private var library
    @Environment(\.locale) private var locale
    @State private var errorMessage: String?

    var body: some View {
        if let choice = sync.lastChoice, account == nil || accounts(choice.question).contains(account) {
            let text = SyncQuestionText(library: library.library, locale: locale)
            VStack(alignment: .leading, spacing: Metrics.xs) {
                HStack(spacing: Metrics.m) {
                    VStack(alignment: .leading, spacing: 2) {
                        Text(text.title(choice.question))
                            .fontWeight(.semibold)
                            .privacySensitiveInFeedback()
                        Text(text.outcome(choice))
                            .privacySensitiveInFeedback()
                    }
                    .font(.app(.subheadline))
                    Spacer(minLength: Metrics.s)
                    if !choice.isOvertaken {
                        Button("Undo") { undo(choice) }
                            .textButtonStyle()
                            .fontWeight(.semibold)
                    }
                    Button {
                        sync.lastChoice = nil
                    } label: {
                        Label("Dismiss", systemImage: "xmark")
                            .labelStyle(.iconOnly)
                    }
                    .foregroundStyle(Palette.secondaryInk)
                }
                .buttonStyle(.borderless)
                if let errorMessage {
                    Text(errorMessage)
                        .font(.app(.footnote))
                        .foregroundStyle(Palette.critical)
                }
            }
            .padding(Metrics.m)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background((choice.isOvertaken ? Palette.warning : Palette.good).opacity(0.12), in: RoundedRectangle(cornerRadius: Metrics.tileRadius, style: .continuous))
        }
    }

    private func accounts(_ question: SyncQuestion) -> [AccountID?] {
        let values: [ValueConflict]
        switch question {
        case .value(let value): values = [value]
        case .checkIn(let checkIn): values = checkIn.values
        case .payment(let payment): return [payment.account]
        }
        return values.map { if case .value(let key, _) = $0.subject { key.account } else { nil } }
    }

    private func undo(_ choice: SyncChoice) {
        Task {
            do {
                errorMessage = nil
                try await sync.undo(choice)
            } catch { errorMessage = EncryptedSyncStore.describe(error) }
        }
    }
}

/// A question's row on the Sync page; on Today it's a `TodayAttentionItem`.
struct SyncQuestionRow: View {
    let question: SyncQuestion
    let open: @MainActor () -> Void

    @Environment(LibraryStore.self) private var library
    @Environment(\.locale) private var locale

    var body: some View {
        let text = SyncQuestionText(library: library.library, locale: locale)
        Button(action: open) {
            HStack(spacing: Metrics.m) {
                Image(systemName: text.systemImage(question))
                    .foregroundStyle(Palette.warning)
                    .accessibilityHidden(true)
                VStack(alignment: .leading, spacing: 2) {
                    Text(text.title(question))
                        .foregroundStyle(Palette.ink)
                        .privacySensitiveInFeedback()
                    AmountSentenceText(text.detail(question))
                        .font(.app(.footnote))
                        .foregroundStyle(Palette.secondaryInk)
                }
                Spacer(minLength: Metrics.s)
                Text(text.action(question))
                    .fontWeight(.semibold)
                    .foregroundStyle(Palette.accent)
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(.isButton)
    }
}

/// Something settled without asking, and what can still be done about it.
struct SyncSettledRow: View {
    let change: SettledChange
    /// Shows both values of a note.
    let seeBoth: (SyncConflict) -> Void

    @Environment(EncryptedSyncStore.self) private var sync
    @Environment(LibraryStore.self) private var library
    @Environment(AppNavigation.self) private var navigation
    @Environment(\.locale) private var locale
    @State private var errorMessage: String?
    /// Whether it asks before it deletes an account, a plan or an instrument.
    @State private var confirmsRemoval = false

    var body: some View {
        let text = SyncQuestionText(library: library.library, locale: locale)
        HStack(spacing: Metrics.m) {
            VStack(alignment: .leading, spacing: 2) {
                Text(text.title(change))
                    .privacySensitiveInFeedback()
                AmountSentenceText(text.detail(change))
                    .font(.app(.footnote))
                    .foregroundStyle(Palette.secondaryInk)
                if let errorMessage {
                    Text(errorMessage)
                        .font(.app(.footnote))
                        .foregroundStyle(Palette.critical)
                }
            }
            .fixedSize(horizontal: false, vertical: true)
            Spacer(minLength: Metrics.s)
            action(text.title(change))
                .textButtonStyle()
                .lineLimit(1)
                .fixedSize()
        }
    }

    @ViewBuilder private func action(_ title: String) -> some View {
        switch change.kind {
        case .imported(let month):
            Button("See Lines") { navigation.showMonth(MonthRoute(account: month.account, through: month.through)) }
        case .kept(let conflict, let subject):
            Button("Remove", role: .destructive) {
                if conflict.location.isEmpty { confirmsRemoval = true } else { settle(conflict, .delete) }
            }
            .disabled(!library.canEdit)
            .confirmationDialog("Remove “\(title)” on all your devices?", isPresented: $confirmsRemoval, titleVisibility: .visible) {
                Button("Remove", role: .destructive) { remove(subject) }
            } message: {
                if case .account = subject { Text("This removes the account and what it still has.") }
            }
        case .changed(let conflict, _):
            if change.field == "note" {
                Button("See Both") { seeBoth(conflict) }
            } else if let other = conflict.versions.dropFirst().first {
                Button("Use Other") { settle(conflict, .value(other.value)) }
                    .disabled(!library.canEdit)
            }
        }
    }

    /// Deletes a whole file, as its own screen does.
    private func remove(_ subject: SettledChange.Subject) {
        Task {
            do {
                errorMessage = nil
                switch subject {
                case .account(let id): try await library.deleteAccount(id)
                case .instrument(let id): try library.deleteInstrument(id)
                case .plan(let id): try library.deletePlan(id)
                case .category, .line, .settings, .trade, .value: break
                }
            } catch { errorMessage = LibraryStore.describe(error) }
        }
    }

    private func settle(_ conflict: SyncConflict, _ choice: SyncAnswer.Choice) {
        Task {
            do {
                errorMessage = nil
                try await sync.settle([SyncAnswer(conflict, choice)])
            } catch { errorMessage = EncryptedSyncStore.describe(error) }
        }
    }
}

/// Both texts of a note that two devices wrote.
struct SyncNotesSheet: View {
    let conflict: SyncConflict

    @Environment(EncryptedSyncStore.self) private var sync
    @Environment(LibraryStore.self) private var library
    @Environment(\.dismiss) private var dismiss
    @Environment(\.locale) private var locale
    @State private var pick = 0
    @State private var errorMessage: String?

    var body: some View {
        let text = SyncQuestionText(library: library.library, locale: locale)
        SyncSheetLayout(title: "Which note stays?", explanation: "It was written on two devices before they could sync.",
                        errorMessage: errorMessage) {
            VStack(spacing: Metrics.m) {
                ForEach(Array(conflict.versions.enumerated()), id: \.offset) { index, version in
                    SyncOption(isOn: pick == index) { pick = index } content: {
                        Text(version.value.stringValue ?? "No note")
                        Text(text.written(version))
                            .font(.app(.subheadline))
                            .foregroundStyle(Palette.secondaryInk)
                    }
                    .privacySensitiveInFeedback()
                }
            }
        } buttons: {
            Button(action: save) { SyncSheetButtonLabel("Use This Note") }
                .buttonStyle(.borderedProminent)
                .controlSize(.large)
                .keyboardShortcut(.defaultAction)
                .disabled(!library.canEdit)
            Button("Cancel") { dismiss() }
                .keyboardShortcut(.cancelAction)
        }
        #if os(macOS)
        .frame(width: 440)
        .frame(minHeight: 360)
        #endif
    }

    private func save() {
        Task {
            do {
                try await sync.settle([SyncAnswer(conflict, .value(conflict.versions[pick].value))])
                dismiss()
            } catch { errorMessage = EncryptedSyncStore.describe(error) }
        }
    }
}
