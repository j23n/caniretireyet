import DeviceSync
import Model
import SwiftUI
import Tracker

extension View {
    /// The sheet that asks a question about what two devices changed.
    func syncQuestionSheet(_ question: Binding<SyncQuestion?>) -> some View {
        sheet(item: question) { SyncQuestionSheet(question: $0) }
    }
}

/// Asks what only the person can decide after two devices changed the same
/// thing (UI.md, "Changed on two devices"). It closes once the question is
/// answered, also on another device, and follows it when its values change.
struct SyncQuestionSheet: View {
    let question: SyncQuestion

    @Environment(EncryptedSyncStore.self) private var sync
    @Environment(\.dismiss) private var dismiss
    /// The question as it was last asked, which stays while the sheet closes.
    @State private var latest: SyncQuestion?
    /// Why the last answer didn't count. It's kept here because a check-in
    /// that another device answered in part goes on with the values left.
    @State private var errorMessage: String?

    var body: some View {
        let asked = sync.review.questions.first { $0.id == question.id }
        let shown = asked ?? latest ?? question
        Group {
            switch shown {
            case .value(let value): SyncValueSheet(question: value, errorMessage: $errorMessage)
            case .checkIn(let checkIn): SyncCheckInSheet(checkIn: checkIn, errorMessage: $errorMessage)
            case .payment(let payment): SyncPaymentSheet(payment: payment)
            }
        }
        // Other values start with nothing chosen, but the message stays.
        .id(shown)
        .onChange(of: asked, initial: true) { before, now in
            if let now { latest = now } else if before != nil { dismiss() }
        }
        #if os(iOS)
        .presentationDragIndicator(.visible)
        #endif
    }
}

/// How each of these sheets is laid out: the question, why it's asked, what
/// to choose from, and the buttons, which stay at the bottom.
struct SyncSheetLayout<Content: View, Buttons: View>: View {
    let title: String
    let explanation: AmountSentence
    var errorMessage: String?
    @ViewBuilder let content: () -> Content
    @ViewBuilder let buttons: () -> Buttons

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: Metrics.l) {
                VStack(alignment: .leading, spacing: Metrics.s) {
                    Text(title)
                        .font(.app(.title2).bold())
                        .accessibilityAddTraits(.isHeader)
                        .privacySensitiveInFeedback()
                    AmountSentenceText(explanation)
                        .foregroundStyle(Palette.secondaryInk)
                }
                .fixedSize(horizontal: false, vertical: true)
                content()
                if let errorMessage {
                    Text(errorMessage)
                        .font(.app(.footnote))
                        .foregroundStyle(Palette.critical)
                }
            }
            .padding(Metrics.xl)
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .safeAreaInset(edge: .bottom, spacing: 0) {
            VStack(spacing: Metrics.m) { buttons() }
                .padding(.horizontal, Metrics.xl)
                .padding(.vertical, Metrics.l)
                .frame(maxWidth: .infinity)
                .background(.bar)
        }
    }
}

/// One of the values to choose from.
struct SyncOption<Content: View>: View {
    let isOn: Bool
    let choose: @MainActor () -> Void
    @ViewBuilder let content: () -> Content

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: Metrics.tileRadius, style: .continuous)
        Button(action: choose) {
            HStack(alignment: .firstTextBaseline, spacing: Metrics.m) {
                Image(systemName: isOn ? "largecircle.fill.circle" : "circle")
                    .foregroundStyle(isOn ? Palette.accent : Palette.mutedInk)
                    .accessibilityHidden(true)
                VStack(alignment: .leading, spacing: Metrics.xs) { content() }
                Spacer(minLength: 0)
            }
            .padding(Metrics.l)
            .background(isOn ? Palette.accent.opacity(0.08) : Palette.card, in: shape)
            .overlay { shape.strokeBorder(isOn ? Palette.accent : Palette.border, lineWidth: 2) }
            .contentShape(shape)
        }
        .buttonStyle(.plain)
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(isOn ? [.isButton, .isSelected] : .isButton)
    }
}

/// The label of a sheet's main button, as wide as the sheet on iPhone.
struct SyncSheetButtonLabel: View {
    let sentence: AmountSentence
    /// Whether it names something of the person's that isn't an amount, such as an age in the plan.
    let isPersonal: Bool

    init(_ sentence: AmountSentence, isPersonal: Bool = false) {
        self.sentence = sentence
        self.isPersonal = isPersonal
    }

    var body: some View {
        Group {
            if sentence.hasAmounts {
                AmountSentenceText(sentence)
            } else {
                // The app's own words stay readable in a feedback screenshot.
                Text(sentence.text).privacySensitiveInFeedback(isPersonal)
            }
        }
        #if os(iOS)
        .frame(maxWidth: .infinity)
        #endif
    }
}

/// *Net worth with this*, under the choices.
struct SyncNetWorthRow: View {
    let title: String
    let netWorth: Decimal

    var body: some View {
        HStack(alignment: .firstTextBaseline) {
            Text(title)
                .foregroundStyle(Palette.secondaryInk)
            Spacer(minLength: Metrics.s)
            AmountText(netWorth, animatesChanges: true)
                .fontWeight(.semibold)
        }
    }
}

/// *Which balance is right?*: the values two devices typed, or another one.
struct SyncValueSheet: View {
    let question: ValueConflict
    @Binding var errorMessage: String?

    @Environment(EncryptedSyncStore.self) private var sync
    @Environment(LibraryStore.self) private var library
    @Environment(PlanStore.self) private var plans
    @Environment(\.dismiss) private var dismiss
    @Environment(\.locale) private var locale

    private enum Pick: Hashable {
        case version(Int)
        case typed
    }

    @State private var pick = Pick.version(0)
    @State private var typed = ""
    /// Each option's last Monday at work, once it's worked out.
    @State private var dates: [Int: String] = [:]
    @State private var isSaving = false

    var body: some View {
        let text = SyncQuestionText(library: library.library, locale: locale)
        SyncSheetLayout(title: text.question(question), explanation: text.explanation(question), errorMessage: errorMessage) {
            VStack(spacing: Metrics.m) {
                ForEach(Array(question.versions.enumerated()), id: \.offset) { index, version in
                    option(index, version, text)
                }
            }
            another
            if let netWorth {
                Divider()
                SyncNetWorthRow(title: "Net worth with this", netWorth: netWorth)
            }
        } buttons: {
            Button(action: save) { SyncSheetButtonLabel(useTitle(text), isPersonal: question.measure == .age) }
                .buttonStyle(.borderedProminent)
                .controlSize(.large)
                .keyboardShortcut(.defaultAction)
                .disabled(chosen == nil || isSaving || !library.canEdit)
            Button("Decide Later") { dismiss() }
                .keyboardShortcut(.cancelAction)
        }
        #if os(macOS)
        .frame(width: 440)
        .frame(minHeight: 480)
        #endif
        .task { await workOutDates() }
    }

    private func option(_ index: Int, _ version: SyncConflict.Version, _ text: SyncQuestionText) -> some View {
        SyncOption(isOn: pick == .version(index)) { pick = .version(index) } content: {
            AmountSentenceText(text.value(version.value, of: question))
                .font(.app(.title3).bold())
                .privacySensitiveInFeedback()
            Group {
                Text(text.written(version))
                if isPlan { Text(dates[index] ?? "Working out your last Monday…") }
            }
            .font(.app(.subheadline))
            .foregroundStyle(Palette.secondaryInk)
            .privacySensitiveInFeedback()
            if index == 0 {
                Text("Counts until you choose")
                    .font(.app(.caption).weight(.semibold))
                    .foregroundStyle(Palette.secondaryInk)
                    .padding(.horizontal, Metrics.s)
                    .padding(.vertical, 3)
                    .background(Palette.page, in: Capsule())
            }
        }
    }

    @ViewBuilder private var another: some View {
        let isAge = question.measure == .age
        if pick == .typed {
            FormNumberField(title: isAge ? "Age" : question.measure == .yearly ? "Amount a month" : "Amount", text: $typed,
                            suffix: isAge ? nil : AmountFormat.symbol(for: currency, locale: locale), allowsNegative: !isAge)
        } else {
            Button(isAge ? "Type Another Age…" : "Type Another Amount…") { pick = .typed }
                .buttonStyle(.borderless)
        }
    }

    // MARK: Values

    private var isPlan: Bool { if case .plan = question.subject { true } else { false } }

    private var currency: CurrencyCode { SyncQuestionText(library: library.library, locale: locale).currency(of: question) }

    /// The value chosen, as the file keeps it. `nil` until one is typed that fits.
    private var chosen: JSONValue? {
        switch pick {
        case .version(let index): return question.versions[index].value
        case .typed:
            guard let number = AmountInput.decimal(from: typed, locale: locale) else { return nil }
            switch question.measure {
            case .age:
                guard number == number.rounded(scale: 0), (1...120).contains(number) else { return nil }
                return .number(number)
            case .yearly: return .string((number * 12).fileString)
            case .amount: return .string(number.fileString)
            }
        }
    }

    private func useTitle(_ text: SyncQuestionText) -> AmountSentence {
        guard let chosen else { return "Use This" }
        return "Use \(text.value(chosen, of: question))"
    }

    private var netWorth: Decimal? {
        guard case .value(_, let field) = question.subject, field.isBalance, let chosen,
              let changed = question.applying(chosen, to: library.library) else { return nil }
        return Valuator(library: changed).netWorth(on: library.asOfDate).total
    }

    private func workOutDates() async {
        guard case .plan(let id, _) = question.subject else { return }
        let library = library.library
        for (index, version) in question.versions.enumerated() {
            guard let document = question.applying(version.value, to: library)?.plans[id] else { continue }
            do {
                let results = try await plans.preview(document, mode: .full)
                dates[index] = SyncQuestionText(library: library, locale: locale).lastMonday(results.headline)
            } catch is CancellationError {
                return
            } catch {
                dates[index] = PlanStore.describe(error)
            }
        }
    }

    private func save() {
        guard let chosen else { return }
        isSaving = true
        errorMessage = nil
        Task {
            do {
                try await sync.choose(.value(question), [SyncAnswer(question.conflict, .value(chosen))])
                dismiss()
            } catch {
                errorMessage = EncryptedSyncStore.describe(error)
            }
            isSaving = false
        }
    }
}
