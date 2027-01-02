import Model
import Planner
import SwiftUI

// Controls shared by the plan editors: number fields, issue rows, the
// collapsible section card and a sheet for editing one item of a list.

/// A number typed by hand: an amount, a percentage (typed as 4,5 for 4.5%)
/// or a whole number. The value changes as you type valid text; leaving
/// the field shows the value again. An empty field is `nil` if `isOptional`.
/// It's in the rounded outline every field has (UI.md, "Fields").
struct PlanNumberField: View {
    let title: String
    @Binding var value: Decimal?
    var kind: PlanNumberText.Kind = .amount
    var prompt: String = ""
    var isOptional = false
    /// Whether it draws the field's outline; off where the row draws a box
    /// of its own around the field and its unit.
    var isOutlined = true

    @State private var text = ""
    @FocusState private var isFocused: Bool
    @Environment(\.locale) private var locale

    init(_ title: String, value: Binding<Decimal?>, kind: PlanNumberText.Kind = .amount, prompt: String = "",
         isOptional: Bool = false, isOutlined: Bool = true) {
        self.title = title
        _value = value
        self.kind = kind
        self.prompt = prompt
        self.isOptional = isOptional
        self.isOutlined = isOutlined
    }

    /// A field for a value that's always set: an empty field keeps it.
    init(_ title: String, value: Binding<Decimal>, kind: PlanNumberText.Kind = .amount, prompt: String = "") {
        self.init(title, value: Binding(value), kind: kind, prompt: prompt, isOptional: false)
    }

    var body: some View {
        if isOutlined {
            field
                .typedFieldOutline(isFocused: isFocused)
        } else {
            field
        }
    }

    private var field: some View {
        TextField(title, text: $text, prompt: Text(prompt))
            .labelsHidden()
            // With a prompt, iOS leaves the title out.
            .accessibilityLabel(Text(verbatim: title))
            .textFieldStyle(.plain)
            .focused($isFocused)
            .multilineTextAlignment(.trailing)
            .monospacedDigit()
            // Not `.privacySensitive()`: what you type shows while amounts are hidden.
            #if os(iOS)
            .numberKeyboard(kind == .integer ? .numberPad : .decimalPad)
            #endif
            .onAppear {
                text = PlanNumberText.text(value, kind: kind, locale: locale)
            }
            .onChange(of: value) { _, newValue in
                if !isFocused { text = PlanNumberText.text(newValue, kind: kind, locale: locale) }
            }
            .onChange(of: text) { _, newText in
                guard isFocused else { return }
                switch PlanNumberText.parse(newText, kind: kind, locale: locale) {
                case .value(let number):
                    if number != value { value = number }
                case .empty:
                    if isOptional, value != nil { value = nil }
                case .unreadable:
                    break
                }
            }
            .onChange(of: isFocused) { _, focused in
                if !focused { text = PlanNumberText.text(value, kind: kind, locale: locale) }
            }
    }
}

extension Binding where Value == Decimal? {
    /// A yearly amount as a month's, in whole units, as the plan's editors
    /// show it (UI.md, "The plan"); a month typed in counts twelve times.
    var perMonth: Binding<Decimal?> {
        Binding(get: { wrappedValue.map { Decimal(wholeNumber: ($0 / 12).doubleValue) } },
                set: { wrappedValue = $0.map { $0 * 12 } })
    }
}

extension Binding where Value == Decimal {
    /// A yearly amount as a month's, in whole units; a month typed in counts twelve times.
    var perMonth: Binding<Decimal> {
        Binding(get: { Decimal(wholeNumber: (wrappedValue / 12).doubleValue) },
                set: { wrappedValue = $0 * 12 })
    }
}

extension Binding where Value == String? {
    /// An optional name as a text field's text: "" for none, and emptying
    /// the field removes the name.
    var orEmpty: Binding<String> {
        Binding<String>(get: { wrappedValue ?? "" }, set: { wrappedValue = $0.isEmpty ? nil : $0 })
    }
}

/// A labelled number field in a form row, with a unit after it.
struct PlanNumberRow: View {
    let title: String
    @Binding var value: Decimal?
    var kind: PlanNumberText.Kind = .amount
    var unit: String?
    var prompt: String = ""
    var isOptional = false

    init(_ title: String, value: Binding<Decimal?>, kind: PlanNumberText.Kind = .amount, unit: String? = nil,
         prompt: String = "", isOptional: Bool = true) {
        self.title = title
        _value = value
        self.kind = kind
        self.unit = unit
        self.prompt = prompt
        self.isOptional = isOptional
    }

    init(_ title: String, value: Binding<Decimal>, kind: PlanNumberText.Kind = .amount, unit: String? = nil,
         prompt: String = "") {
        self.init(title, value: Binding(value), kind: kind, unit: unit, prompt: prompt, isOptional: false)
    }

    var body: some View {
        LabeledContent {
            HStack(spacing: Metrics.xs) {
                PlanNumberField(title, value: $value, kind: kind, prompt: prompt, isOptional: isOptional)
                    .frame(maxWidth: 140)
                if let unit {
                    Text(unit)
                        .foregroundStyle(Palette.secondaryInk)
                }
            }
        } label: {
            Text(title)
        }
    }
}

/// One problem: ⚠︎ for a warning, ⛔︎ for an error that stops the plan.
struct PlanIssueLine: View {
    let message: String
    let isError: Bool

    init(message: String, isError: Bool) {
        self.message = message
        self.isError = isError
    }

    init(_ issue: PlanIssue) {
        self.init(message: issue.message, isError: issue.isError)
    }

    var body: some View {
        Label {
            Text(message)
                .font(.app(.footnote))
                .foregroundStyle(Palette.ink)
                .fixedSize(horizontal: false, vertical: true)
                .privacySensitiveInFeedback()
        } icon: {
            Image(systemName: isError ? "xmark.octagon.fill" : "exclamationmark.triangle.fill")
                .foregroundStyle(isError ? Palette.critical : Palette.warning)
        }
        .accessibilityLabel(Text("\(isError ? "Error" : "Warning"): \(message)"))
    }
}

/// A count of problems, for a card's header: "⚠︎ 1".
struct PlanIssueBadge: View {
    let issues: [PlanIssue]

    var body: some View {
        let errors = issues.filter(\.isError).count
        let spoken: String = errors > 0 ? "\(issues.count) problems, \(errors) stopping the plan"
            : "\(issues.count) warnings"
        if !issues.isEmpty {
            Label(String(issues.count), systemImage: errors > 0 ? "xmark.octagon.fill" : "exclamationmark.triangle.fill")
                .labelStyle(.titleAndIcon)
                .font(.app(.caption).weight(.semibold))
                .monospacedDigit()
                .foregroundStyle(errors > 0 ? Palette.critical : Palette.warning)
                .accessibilityLabel(Text(spoken))
        }
    }
}

/// A collapsible card of *Assumptions…* (UI.md, "The editors"): a
/// title and a one-line summary when collapsed, the editor when expanded.
struct PlanSectionCard<Content: View>: View {
    let section: PlanInputSection
    let summary: AmountSentence
    /// The section's issues: counted in the header, listed under the editor.
    let issues: [PlanIssue]
    @Binding var isExpanded: Bool
    private let content: Content

    init(section: PlanInputSection, summary: AmountSentence, issues: [PlanIssue], isExpanded: Binding<Bool>,
         @ViewBuilder content: () -> Content) {
        self.section = section
        self.summary = summary
        self.issues = issues
        _isExpanded = isExpanded
        self.content = content()
    }

    var body: some View {
        VStack(alignment: .leading, spacing: Metrics.m) {
            Button {
                withAnimation(.snappy) { isExpanded.toggle() }
            } label: {
                header
            }
            .buttonStyle(.plain)
            .accessibilityHint(Text(hint))
            if isExpanded {
                VStack(alignment: .leading, spacing: Metrics.m) {
                    content
                    ForEach(issues, id: \.self) { issue in
                        PlanIssueLine(issue)
                    }
                }
            }
        }
        .padding(Metrics.m)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Palette.card, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
        .overlay {
            RoundedRectangle(cornerRadius: 12, style: .continuous)
                .strokeBorder(Palette.border, lineWidth: 1)
        }
    }

    private var hint: String {
        isExpanded ? "Collapses the section" : "Shows the section's inputs"
    }

    private var header: some View {
        HStack(alignment: .firstTextBaseline, spacing: Metrics.s) {
            Image(systemName: section.systemImage)
                .foregroundStyle(Palette.accent)
                .frame(width: 20)
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 2) {
                Text(section.title)
                    .font(.app(.subheadline).weight(.semibold))
                    .foregroundStyle(Palette.ink)
                if !isExpanded {
                    AmountSentenceText(summary)
                        .font(.app(.footnote))
                        .foregroundStyle(Palette.secondaryInk)
                        .lineLimit(2)
                }
            }
            Spacer(minLength: Metrics.s)
            PlanIssueBadge(issues: issues)
            Image(systemName: "chevron.right")
                .font(.app(.footnote).weight(.semibold))
                .foregroundStyle(Palette.mutedInk)
                .rotationEffect(.degrees(isExpanded ? 90 : 0))
                .accessibilityHidden(true)
        }
        .contentShape(Rectangle())
    }
}

/// What an edit sheet's *With this change* shows the edited copy in: the
/// plan on screen, and how the edited item goes into it.
@MainActor
struct PlanEditPreview<Item> {
    let session: PlanSession
    /// Whether the item is new, so the plan changes even before it's edited.
    var isNew = false
    /// The plan with the edited item in it.
    let applying: (inout PlanDocument, Item) -> Void

    /// The plan with `item` in it; `nil` without a plan.
    func candidate(_ item: Item) -> PlanDocument? {
        guard var plan = session.plan else { return nil }
        applying(&plan, item)
        return plan
    }
}

/// A sheet editing a copy of one item: the form first, then, with a
/// `preview`, *With this change* (``PlanChangePreview``), what the edited
/// copy does to your date before it's applied, and *Save as a New Plan…*.
/// *Done* (*Apply* with a preview) hands the item back, *Delete* removes
/// it. Once the item is changed, swiping the sheet down does nothing:
/// *Cancel* discards the change.
struct PlanItemEditor<Item: Equatable, Content: View>: View {
    let title: String
    let preview: PlanEditPreview<Item>?
    let onSave: (Item) -> Void
    let onDelete: (() -> Void)?
    private let content: (Binding<Item>) -> Content

    @State private var item: Item
    /// The item as the sheet opened with it.
    @State private var original: Item
    @Environment(\.dismiss) private var dismiss

    init(_ title: String, item: Item, preview: PlanEditPreview<Item>? = nil, onSave: @escaping (Item) -> Void,
         onDelete: (() -> Void)? = nil, @ViewBuilder content: @escaping (Binding<Item>) -> Content) {
        self.title = title
        self.preview = preview
        self.onSave = onSave
        self.onDelete = onDelete
        self.content = content
        _item = State(initialValue: item)
        _original = State(initialValue: item)
    }

    var body: some View {
        NavigationStack {
            Form {
                content($item)
                if let preview {
                    PlanEditPreviewSection(session: preview.session,
                                           candidate: item == original && !preview.isNew ? nil
                                               : preview.candidate(item),
                                           onSaved: { dismiss() })
                }
                if let onDelete {
                    Section {
                        Button("Delete", role: .destructive) {
                            onDelete()
                            dismiss()
                        }
                    }
                }
            }
            .formStyle(.grouped)
            .navigationTitle(title)
            #if os(iOS)
            .navigationBarTitleDisplayMode(.inline)
            #endif
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button(preview == nil ? "Done" : "Apply") {
                        onSave(item)
                        dismiss()
                    }
                }
            }
        }
        .interactiveDismissDisabled(item != original)
        #if os(macOS)
        .frame(minWidth: 480, minHeight: 600)
        #endif
    }
}

/// An edit sheet's *With this change*: what the edited copy of the plan
/// does (``PlanChangePreview``), then *Save as a New Plan…*, which keeps
/// the copy as a plan of its own and leaves this one as it was.
private struct PlanEditPreviewSection: View {
    let session: PlanSession
    /// The plan with the change; `nil` before a change.
    let candidate: PlanDocument?
    let onSaved: () -> Void

    @Environment(PlusStore.self) private var plus
    @State private var isNaming = false

    var body: some View {
        Section("With this change") {
            PlanChangePreview(session: session, candidate: candidate)
                .padding(.vertical, Metrics.s)
                .listRowBackground(Color.clear)
            Button("Save as a New Plan…") {
                plus.unlock(.morePlans) { isNaming = true }
            }
            .disabled(candidate == nil || !session.canEdit)
            .planSaveAsPlan(session: session, isPresented: $isNaming, document: candidate, onSaved: onSaved)
        }
    }
}

#Preview("Controls") {
    @Previewable @State var amount: Decimal = 36_000
    Form {
        PlanNumberRow("Spending", value: $amount, unit: "/yr")
        PlanIssueLine(message: "Spending can't be negative.", isError: true)
    }
    .formStyle(.grouped)
    .previewEnvironment()
}
