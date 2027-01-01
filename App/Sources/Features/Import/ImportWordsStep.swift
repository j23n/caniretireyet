import Foundation
import Importer
import Model
import SwiftUI

/// The Words step (UI.md, "Import"): what each word a broker's file uses
/// for a transaction means, asked only for the words the app doesn't know.
/// A section per word: what its rows say, and the choices.
struct ImportWordsStep: View {
    let model: ImportController

    @Environment(\.locale) private var locale
    @Environment(\.pageLayout) private var layout

    private var isCompact: Bool { !layout.isWide }

    var body: some View {
        let flow = model.flow
        let words = flow.askedWords
        Form {
            ForEach(words) { word in
                Section {
                    ForEach(ImportFlow.typeChoices, id: \.self) { type in
                        choice(type, for: word)
                    }
                } header: {
                    VStack(alignment: .leading, spacing: Metrics.xs) {
                        if words.count > 1 || !isCompact {
                            Text(words.count > 1 ? "“\(word.word)”" : flow.wordsTitle)
                                .font(.app(isCompact ? .headline : .title2).bold())
                                .foregroundStyle(Palette.ink)
                                .privacySensitiveInFeedback()
                        }
                        AmountSentenceText(word.detail(locale: locale))
                            .font(.app(.subheadline))
                            .foregroundStyle(Palette.secondaryInk)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    .textCase(nil)
                    .padding(.bottom, Metrics.xs)
                } footer: {
                    if word.id == words.last?.id {
                        Text(flow.wordsNote)
                    }
                }
            }
        }
        .formStyle(.grouped)
    }

    private func choice(_ type: TradeType, for word: ImportAskedWord) -> some View {
        Button {
            model.flow.answer(word: word.word, with: type)
        } label: {
            HStack(spacing: Metrics.s) {
                Text(ImportFlow.wordChoiceName(type))
                    .foregroundStyle(Palette.ink)
                Spacer(minLength: Metrics.s)
                if word.type == type {
                    Image(systemName: "checkmark")
                        .fontWeight(.semibold)
                        .foregroundStyle(Palette.accent)
                        .accessibilityHidden(true)
                }
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(word.type == type ? .isSelected : [])
    }
}

/// Every word a broker's file uses for a transaction and the trade type its
/// rows become, and how the file signs its amounts: sections of *How It's
/// Read*'s More Options.
struct ImportTypeSections: View {
    let model: ImportController

    var body: some View {
        let flow = model.flow
        Section {
            if !flow.hasTypeColumn {
                Text("The file has no column of types: each row with a positive quantity is a buy, and one with "
                    + "a negative quantity a sell. If a column holds the types, choose “Trade type” for it.")
                    .foregroundStyle(Palette.secondaryInk)
            }
            ForEach(flow.typeRows) { row in
                ImportTypeRowView(model: model, row: row)
            }
        } header: {
            Text("Words in the file")
        } footer: {
            Text("Each word the file uses for a transaction becomes a trade type.")
        }
        Section {
            Picker("Amounts", selection: Binding(get: { model.flow.amountSign },
                                                 set: { model.flow.setAmountSign($0) })) {
                ForEach(TradeAmountSign.knownValues, id: \.self) { sign in
                    Text(ImportFlow.amountSignName(sign)).tag(sign)
                }
            }
            .pickerStyle(.menu)
            ForEach(flow.tradeSignNotes, id: \.self) { note in
                Label(note, systemImage: "info.circle")
                    .font(.app(.footnote))
                    .foregroundStyle(Palette.secondaryInk)
                    .privacySensitiveInFeedback()
            }
        } header: {
            Text("Signs")
        } footer: {
            Text("Quantities, fees and taxes are made positive: the type says the direction. An amount is the "
                + "cash a trade moved, negative for buys, fees, taxes and withdrawals. Automatic keeps the signs "
                + "of a column that writes any, and otherwise takes each one from its type.")
        }
    }
}

/// A type word of the file and the trade type its rows become.
private struct ImportTypeRowView: View {
    let model: ImportController
    let row: TradeTypeValue

    var body: some View {
        LabeledContent {
            PillPicker(row.value, selection: Binding(get: { row.type }, set: { type in
                model.flow.setTradeType(type, for: row.value)
            }), value: ImportFlow.typeChoiceName(row.type), showsTitle: false) {
                if row.type == nil {
                    Text(ImportFlow.typeChoiceName(nil)).tag(TradeType?.none)
                }
                ForEach(ImportFlow.typeChoices, id: \.self) { type in
                    Text(ImportFlow.typeChoiceName(type)).tag(TradeType?.some(type))
                }
            }
        } label: {
            VStack(alignment: .leading, spacing: 2) {
                Label("“\(row.value)”", systemImage: row.type == nil ? "exclamationmark.triangle.fill"
                    : "arrow.right.circle")
                    .privacySensitiveInFeedback()
                Text(detail)
                    .font(.app(.caption))
                    .foregroundStyle(row.type == nil ? Palette.warning : Palette.secondaryInk)
                if row.canReset, let suggestion = row.suggestion {
                    Button("Use \(TradeTypeDisplay.name(suggestion)), the usual meaning") {
                        model.flow.setTradeType(nil, for: row.value)
                    }
                    .font(.app(.caption))
                    .textButtonStyle()
                }
            }
        }
    }

    /// E.g. "3 rows · The usual word".
    private var detail: String {
        (row.count == 1 ? "1 row" : "\(row.count) rows") + " · " + row.sourceTitle
    }
}

#Preview("Words") {
    NavigationStack {
        ImportPreviewHost(step: .types, file: .trades)
    }
    .previewEnvironment()
}
