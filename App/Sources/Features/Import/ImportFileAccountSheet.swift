import Foundation
import Importer
import Model
import SwiftUI

/// Which account a file is from (UI.md, "Import"): the file's whole name,
/// its first lines when its account isn't known, the accounts it can be
/// from, and *New Account…*. Choosing one closes the sheet: the account
/// says how the file is read. *How It's Read* is at the top.
struct ImportFileAccountSheet: View {
    let model: ImportController
    /// The batch's file.
    let file: Int
    let showReading: () -> Void

    @Environment(LibraryStore.self) private var library
    @Environment(\.dismiss) private var dismiss
    @Environment(\.locale) private var locale

    var body: some View {
        NavigationStack {
            if let row = model.flow.fileRow(file) {
                form(row)
            }
        }
        #if os(macOS)
        .frame(minWidth: 460, idealWidth: 500, minHeight: 480, idealHeight: 580)
        #endif
    }

    private func form(_ row: ImportFileRow) -> some View {
        Form {
            Section {
                VStack(alignment: .leading, spacing: Metrics.xs) {
                    Text("Which account is it from?")
                        .font(.app(.headline))
                        .foregroundStyle(Palette.ink)
                    Text(verbatim: row.name)
                        .font(.app(.subheadline))
                        .foregroundStyle(Palette.secondaryInk)
                        .fixedSize(horizontal: false, vertical: true)
                        .privacySensitiveInFeedback()
                }
                .accessibilityElement(children: .combine)
                if row.needsAccount {
                    firstLines(row)
                }
            }
            Section {
                ForEach(model.flow.accountChoices(forFile: file)) { choice in
                    choiceRow(choice)
                }
                NavigationLink("New Account…") {
                    NewAccountScreen(added: choose)
                }
                .disabled(!library.canEdit)
            }
        }
        .formStyle(.grouped)
        .navigationTitle("Account")
        #if os(iOS)
        .navigationBarTitleDisplayMode(.inline)
        #endif
        .toolbar {
            ToolbarItem(placement: .cancellationAction) {
                Button("Cancel") { dismiss() }
            }
            ToolbarItem(placement: .primaryAction) {
                Button("How It's Read", action: showReading)
            }
        }
    }

    /// The first lines of the file, and how many it has in all.
    private func firstLines(_ row: ImportFileRow) -> some View {
        VStack(alignment: .leading, spacing: Metrics.xs) {
            let lines = model.flow.firstLines(ofFile: file, locale: locale)
            ForEach(Array(lines.enumerated()), id: \.offset) { _, line in
                HStack(alignment: .firstTextBaseline, spacing: Metrics.s) {
                    Text(verbatim: line.text)
                        .lineLimit(1)
                        .privacySensitiveInFeedback()
                    Spacer(minLength: Metrics.s)
                    if let amount = line.amount {
                        AmountText(amount, currency: nil, precision: .cents, signed: true)
                    }
                }
            }
            Text("\(row.linesText) in all")
                .font(.app(.footnote))
                .foregroundStyle(Palette.secondaryInk)
                .privacySensitiveInFeedback()
        }
        .font(.app(.subheadline))
    }

    private func choiceRow(_ choice: ImportAccountChoice) -> some View {
        Button {
            choose(choice.id)
        } label: {
            HStack(spacing: Metrics.s) {
                VStack(alignment: .leading, spacing: 2) {
                    Text(verbatim: choice.name)
                        .foregroundStyle(Palette.ink)
                        .privacySensitiveInFeedback()
                    if choice.hasAnotherFile {
                        Text("Has a file already")
                            .font(.app(.footnote))
                            .foregroundStyle(Palette.secondaryInk)
                    }
                }
                Spacer(minLength: Metrics.s)
                if choice.isChosen {
                    Image(systemName: "checkmark")
                        .fontWeight(.semibold)
                        .foregroundStyle(Palette.accent)
                        .accessibilityHidden(true)
                }
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(choice.isChosen ? .isSelected : [])
    }

    /// Makes `account` the file's, one just added included: the import
    /// follows the library first, so it knows it.
    private func choose(_ account: AccountID) {
        model.libraryChanged(library.library)
        if model.flow.fileAccountChoices.contains(where: { $0.id == account }) {
            model.flow.setBatchAccount(account, forFile: file)
        }
        dismiss()
    }
}
