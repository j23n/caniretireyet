import Foundation
import Importer
import Model
import Prices
import SwiftUI

/// The last step, Done. Bank and broker files get a page of their own
/// (``ImportStatementDone``). Any other file: what the import did, Undo
/// import (which puts the backup back), and Save as profile, so the next
/// file of the same shape imports in one step; the starting estimates it
/// can replace, and the answer (``ImportAnswerFollowUp``). When the
/// import's positions are valued on dates without a price ("12 past
/// values have no price for XAU"), it offers *Fill In Past Prices…*. When
/// it created instruments without a price source, it offers *Find Price
/// Sources…*.
struct ImportDoneStep: View {
    let model: ImportController

    @Environment(LibraryStore.self) private var library
    @Environment(PriceStore.self) private var prices
    @State private var profileName = ""
    @State private var profileID = ""
    @State private var isIDEdited = false
    @State private var isConfirmingUndo = false
    @State private var pastPriceOffers: [String] = []
    @State private var fillsPastPrices = false
    @State private var findsPriceSources = false

    var body: some View {
        Group {
            if model.flow.isBatch, let receipt = model.receipt {
                let unpriced = unpricedInstruments(receipt)
                ImportStatementDone(model: model, receipt: receipt,
                                    findPriceSources: unpriced.isEmpty ? nil : { findsPriceSources = true },
                                    fillPastPrices: pastPriceOffers.isEmpty ? nil : { fillsPastPrices = true }) {
                    isConfirmingUndo = true
                }
            } else {
                form
            }
        }
        .onAppear {
            suggestProfile()
            updatePastPriceOffers()
        }
        .onChange(of: model.receipt) { _, _ in updatePastPriceOffers() }
        .onChange(of: library.revision) { _, _ in updatePastPriceOffers() }
        .pastPricesSheet(isPresented: $fillsPastPrices)
        .priceSourceFinderSheet(isPresented: $findsPriceSources,
                                instruments: model.receipt?.createdInstrumentIDs ?? [])
        .onChange(of: profileName) { _, name in
            if !isIDEdited { profileID = model.flow.suggestedProfileID(for: name) }
        }
        .confirmationDialog("Undo this import?", isPresented: $isConfirmingUndo, titleVisibility: .visible) {
            Button("Undo Import", role: .destructive) {
                Task { await model.undoImport(in: library) }
            }
        } message: {
            Text(model.flow.isBatch
                 ? "What it changed goes back to how it was before, and you're back on Review with the files as "
                    + "they were. Edits made since the import stay."
                 : "What it changed goes back to how it was before, and the files it created are deleted. Edits "
                    + "made since the import stay. A copy of the files as they are now is kept in backups.")
        }
    }

    /// Any other file: what the import did, its offers, Undo and Save as profile.
    private var form: some View {
        Form {
            // Done comes only after an import, which leaves its receipt.
            if let receipt = model.receipt {
                summarySection(receipt)
                ImportAnswerFollowUp(model: model, receipt: receipt, style: .section)
                let unpriced = unpricedInstruments(receipt)
                if !unpriced.isEmpty {
                    priceSourcesSection(unpriced)
                }
                if !pastPriceOffers.isEmpty {
                    pastPricesSection
                }
                if receipt.hasChanges {
                    undoSection(receipt)
                }
                profileSection(receipt)
            }
        }
        .formStyle(.grouped)
    }

    // MARK: Summary

    private func summarySection(_ receipt: ImportReceipt) -> some View {
        Section {
            if receipt.isUndone, !receipt.undoNotes.isEmpty {
                StatusBanner(.warning, "The import was undone, except for later changes",
                             message: receipt.undoNotes.joined(separator: "\n"), personal: .message)
            } else if receipt.isUndone {
                StatusBanner(.info, "The import was undone",
                             message: "The library's files are back to how they were before it.")
            } else if receipt.hasChanges {
                StatusBanner(.success, receipt.summary ?? "Imported \(receipt.fileName)", personal: .title)
            } else if receipt.kept > 0 {
                StatusBanner(.info, "Nothing changed", message: "Every record that differs was a conflict, and the "
                    + "library's values were kept.")
            } else {
                StatusBanner(.info, "Nothing to import", message: "The library already has everything in the file.")
            }
            countRow("Records added", receipt.added)
            countRow("Records filled in", receipt.updated)
            countRow("Conflicts overwritten", receipt.overwritten)
            countRow("Trades removed", receipt.removed)
            countRow(receipt.undecided > 0 ? "Conflicts kept (\(receipt.undecided) undecided)" : "Conflicts kept",
                     receipt.kept)
            countRow("Already in the library", receipt.identical)
            countRow("Left out", receipt.skipped)
            countRow("Of them, trades", receipt.trades)
            namesRow("New accounts", receipt.createdAccounts)
            namesRow("New instruments", receipt.createdInstruments)
            namesRow("Closed accounts", receipt.closedAccounts)
            namesRow("Now recording trades", receipt.tradesAccounts)
        } header: {
            Text("Summary")
        }
    }

    @ViewBuilder
    private func countRow(_ title: String, _ count: Int) -> some View {
        if count > 0 {
            LabeledContent(title) {
                Text(verbatim: "\(count)")
                    .monospacedDigit()
            }
        }
    }

    @ViewBuilder
    private func namesRow(_ title: String, _ names: [String]) -> some View {
        if !names.isEmpty {
            LabeledContent(title, value: names.joined(separator: ", "))
                .privacySensitiveInFeedback()
        }
    }

    // MARK: Price sources

    /// The instruments the import created that have no price source now, by name.
    private func unpricedInstruments(_ receipt: ImportReceipt) -> [Instrument] {
        guard receipt.hasChanges, !receipt.isUndone else { return [] }
        return PriceSourceFinder.instrumentsWithoutSource(receipt.createdInstrumentIDs, in: library.library)
    }

    /// The new instruments without a price source, and *Find Price Sources…*.
    private func priceSourcesSection(_ instruments: [Instrument]) -> some View {
        Section {
            ForEach(instruments) { instrument in
                Label(instrument.name, systemImage: "magnifyingglass")
                    .privacySensitiveInFeedback()
            }
            Button("Find Price Sources…") { findsPriceSources = true }
                .disabled(!library.canEdit)
        } header: {
            Text("Price sources")
        } footer: {
            Text("These new instruments have no price source, so their prices are typed in under Prices. "
                + "Find Price Sources searches Yahoo Finance by each one's ISIN, ticker or name, and only those "
                + "leave this device.")
        }
    }

    // MARK: Past prices

    /// "12 past values have no price for XAU", and *Fill In Past Prices…*.
    private var pastPricesSection: some View {
        Section {
            ForEach(pastPriceOffers, id: \.self) { offer in
                Label(offer, systemImage: "tag.slash")
                    .privacySensitiveInFeedback()
            }
            Button("Fill In Past Prices…") { fillsPastPrices = true }
                .disabled(!library.canEdit)
        } header: {
            Text("Past prices")
        } footer: {
            Text("These values are counted at an older price, or none, because the file has no price for their "
                + "dates. Fill In Past Prices fetches them from Yahoo Finance and the ECB, and replaces "
                + "nothing already saved.")
        }
    }

    /// The imported instruments valued on dates without a price, now.
    private func updatePastPriceOffers() {
        guard let receipt = model.receipt, receipt.hasChanges, !receipt.isUndone else {
            pastPriceOffers = []
            return
        }
        let plan = PastPricePlan(needs: prices.pastPriceNeeds(for: library.library), library: library.library)
        pastPriceOffers = plan.offers(among: receipt.importedInstruments, library: library.library)
    }

    // MARK: Undo

    private func undoSection(_ receipt: ImportReceipt) -> some View {
        Section {
            Button("Undo Import", role: .destructive) {
                isConfirmingUndo = true
            }
            .disabled(!receipt.canUndo || model.isWorking || !library.canEdit)
        } header: {
            Text("Undo")
        } footer: {
            Text(Self.undoFooter(receipt))
        }
    }

    private static func undoFooter(_ receipt: ImportReceipt) -> String {
        let files = receipt.changedFileCount == 1 ? "1 file" : "\(receipt.changedFileCount) files"
        if receipt.isUndone, !receipt.undoNotes.isEmpty {
            return "Undone, except for what changed after the import, which was left in place."
        }
        if receipt.isUndone { return "Undone: the \(files) it wrote were put back." }
        if receipt.replacedEstimates {
            return "Not offered once your round amounts were replaced, which undoing the import would leave "
                + "behind. Both edits have backups in Files & backups."
        }
        if let backup = receipt.backup {
            return "The import wrote \(files). They were copied to \(backup.path) first; undoing puts back what the "
                + "import changed and leaves later edits alone."
        }
        return "The import wrote \(files)."
    }

    // MARK: Save as profile

    private func profileSection(_ receipt: ImportReceipt) -> some View {
        let problem = model.problemSaving(id: profileID, name: profileName)
        return Section {
            FormTextField(title: "Name", text: $profileName)
            FormTextField(title: "ID", text: Binding(get: { profileID }, set: { id in
                profileID = id
                isIDEdited = true
            }))
            .autocorrectionDisabled()
            #if os(iOS)
            .textInputAutocapitalization(.never)
            #endif
            if let problem {
                Label(problem, systemImage: "exclamationmark.triangle")
                    .font(.app(.footnote))
                    .foregroundStyle(Palette.warning)
                    .privacySensitiveInFeedback()
            }
            Button(receipt.savedProfile == nil ? "Save Profile" : "Save Again") {
                _ = model.saveProfile(id: profileID, name: profileName, in: library)
            }
            .disabled(problem != nil || !library.canEdit)
            if let saved = receipt.savedProfile {
                Label("Saved as imports/\(saved.rawValue).json", systemImage: "checkmark.circle")
                    .foregroundStyle(Palette.good)
                    .privacySensitiveInFeedback()
            }
        } header: {
            Text("Save as profile")
        } footer: {
            Text("The mapping, with every format written out, in the library's imports folder. The next file of the "
                + "same shape imports in one step, here, on your other devices, or with “\(cliCommand)”.")
                .privacySensitiveInFeedback()
        }
    }

    /// The CLI command that imports with the profile.
    private var cliCommand: String {
        let id = profileID.isEmpty ? "<id>" : profileID
        return "retire import --profile \(id)"
    }

    private func suggestProfile() {
        guard profileName.isEmpty else { return }
        profileName = model.flow.suggestedProfileName
        profileID = model.flow.suggestedProfileID(for: profileName)
    }
}

#Preview("Done") {
    NavigationStack {
        ImportPreviewHost(step: .done)
    }
    .previewEnvironment()
}
