import Foundation
import Model
import SwiftUI
import Tracker

extension EnvironmentValues {
    /// Closes the Import screen when it has an import of its own (a sheet,
    /// or pushed on another flow's stack); `nil` on the Mac and iPad page,
    /// which keeps its import. Bank and broker files' Done calls it.
    @Entry var importClose: (@MainActor () -> Void)?
}

extension View {
    /// The Import screen's steps along the top and its bar at the bottom:
    /// Review's own bar for bank and broker files, and neither on their Done,
    /// which is a page of its own (``ImportFlow/showsImportBars``).
    func importBars(model: ImportController) -> some View {
        modifier(ImportBars(model: model))
    }
}

private struct ImportBars: ViewModifier {
    let model: ImportController

    func body(content: Content) -> some View {
        content
            .safeAreaInset(edge: .top, spacing: 0) {
                if model.flow.showsImportBars {
                    ImportStepBar(model: model)
                }
            }
            .safeAreaInset(edge: .bottom, spacing: 0) {
                if model.flow.step == .preview, model.flow.isBatch {
                    ImportReviewBottomBar(model: model)
                } else if model.flow.showsImportBars {
                    ImportBottomBar(model: model)
                }
            }
    }
}

/// Bank and broker files' Done (UI.md, "Import"): a page of its own,
/// centered, with no bars. "Imported 26 months for 3 accounts", the starting
/// estimates it can replace and the answer (``ImportAnswerFollowUp``), pay
/// that waits for a job, what waits to be sorted, new investments without
/// prices, the accounts still to update (``StillToUpdateCard``), what was
/// remembered for next time, then *Undo Import*, *Open So Far* and *Done*.
/// Undone with later changes kept, it says what stayed.
struct ImportStatementDone: View {
    let model: ImportController
    let receipt: ImportReceipt
    /// Finds sources for the new investments without one, and prices for
    /// past values without one; `nil` when there are none. The Done step
    /// holds their sheets.
    var findPriceSources: (() -> Void)?
    var fillPastPrices: (() -> Void)?
    /// Asks before undoing; the Done step holds the dialog.
    let confirmUndo: () -> Void

    @Environment(LibraryStore.self) private var library
    @Environment(BudgetStore.self) private var budgets
    @Environment(AppNavigation.self) private var navigation
    @Environment(\.importClose) private var close
    @Environment(\.locale) private var locale
    @Environment(\.pageLayout) private var layout

    private var isCompact: Bool { !layout.isWide }

    var body: some View {
        ScrollView {
            VStack(spacing: 22) {
                Image(systemName: receipt.isUndone ? "arrow.uturn.backward.circle.fill" : "checkmark.circle.fill")
                    .font(.system(size: isCompact ? 64 : 56))
                    .foregroundStyle(receipt.isUndone ? Palette.warning : Palette.good)
                    .accessibilityHidden(true)
                VStack(spacing: Metrics.s) {
                    Text(title)
                        .font(.app(.title).bold())
                        .foregroundStyle(Palette.ink)
                        .multilineTextAlignment(.center)
                        .accessibilityAddTraits(.isHeader)
                    if receipt.isUndone {
                        Text(receipt.undoNotes.joined(separator: "\n"))
                            .font(.app(.body))
                            .foregroundStyle(Palette.secondaryInk)
                            .multilineTextAlignment(.center)
                            .fixedSize(horizontal: false, vertical: true)
                            .privacySensitiveInFeedback()
                    }
                }
                ImportAnswerFollowUp(model: model, receipt: receipt)
                payToGive
                toSort
                missingPrices
                if hasNewLines {
                    StillToUpdateCard { accounts in leave { $0.update(accounts) } }
                }
                if !receipt.isUndone, !receipt.remembered.isEmpty {
                    ImportRememberedCard(items: receipt.remembered)
                }
                buttons
            }
            .frame(maxWidth: 560)
            .padding(.horizontal, isCompact ? Metrics.l : Metrics.xl)
            .padding(.vertical, isCompact ? Metrics.xl : 48)
            .frame(maxWidth: .infinity)
        }
        .scrollBounceBehavior(.basedOnSize)
        .background(Palette.page)
        #if os(iOS)
        .toolbar(isCompact ? .hidden : .automatic, for: .navigationBar)
        #endif
    }

    /// "Imported 26 months for 3 accounts".
    private var title: String {
        if receipt.isUndone { return "The import was undone, except for later changes" }
        return receipt.summary ?? "Imported \(receipt.fileName)"
    }

    /// Whether the import has lines from after the last check-in's month: with
    /// only older ones, what's left of this month isn't the question.
    private var hasNewLines: Bool {
        guard !receipt.isUndone, let last = receipt.newMonths.max() else { return false }
        return library.latestCheckIn.map { last > $0.yearMonth } ?? true
    }

    /// The pay that came in and has no job yet, while pay gets one.
    @ViewBuilder
    private var payToGive: some View {
        if !receipt.isUndone, !receipt.newMonths.isEmpty, let pay = budgets.payPlan, pay.isWaiting,
           let month = pay.payMonth {
            let words = PayJobWords(library: library, budgets: budgets, locale: locale)
            HStack(spacing: Metrics.m) {
                EmojiDisc(emoji: "💵", tint: CategoryTint(.green))
                VStack(alignment: .leading, spacing: 2) {
                    Text(verbatim: "\(words.pay(month)) is in")
                        .font(.app(.body))
                        .foregroundStyle(Palette.ink)
                        .privacySensitiveInFeedback()
                    AmountSentenceText("\(amount: words.amount(pay.withoutJob)) to give a job")
                        .font(.app(.footnote))
                        .foregroundStyle(Palette.secondaryInk)
                }
                .fixedSize(horizontal: false, vertical: true)
                Spacer(minLength: 0)
                Button("Give It a Job") { leave { $0.showBudget(sheet: .giveJobs) } }
                    .buttonStyle(.bordered)
                    .disabled(!library.canEdit)
            }
            .onCard()
        }
    }

    /// The spending of the latest imported month that waits for a category,
    /// with a button to sort it.
    @ViewBuilder
    private var toSort: some View {
        if !receipt.isUndone, let waiting = SortQueue.waiting(in: receipt.newMonths, month: { budgets.month($0) }) {
            HStack(spacing: Metrics.m) {
                Text(verbatim: "\(Wording.count(waiting.count, "transaction")) of "
                    + "\(AmountFormat.monthName(waiting.month.firstDay, locale: locale)) "
                    + "\(waiting.count == 1 ? "has" : "have") no category yet.")
                    .font(.app(.body))
                    .foregroundStyle(Palette.ink)
                    .fixedSize(horizontal: false, vertical: true)
                    .privacySensitiveInFeedback()
                Spacer(minLength: 0)
                Button("Sort \(waiting.count)") {
                    leave { $0.showBudget(BudgetPlace(month: waiting.month), sheet: .sort([waiting.month])) }
                }
                .buttonStyle(.bordered)
                .disabled(!library.canEdit)
            }
            .onCard()
        }
    }

    /// New investments without a price source, and past values without a
    /// price, each with what finds them.
    @ViewBuilder
    private var missingPrices: some View {
        if let findPriceSources {
            priceOffer("New investments have no price source yet.", "Find Sources…", findPriceSources)
        }
        if let fillPastPrices {
            priceOffer("Some past values have no price of their day.", "Fill In Prices…", fillPastPrices)
        }
    }

    private func priceOffer(_ text: LocalizedStringKey, _ title: LocalizedStringKey,
                            _ action: @escaping () -> Void) -> some View {
        HStack(spacing: Metrics.m) {
            Text(text)
                .font(.app(.body))
                .foregroundStyle(Palette.ink)
                .fixedSize(horizontal: false, vertical: true)
            Spacer(minLength: 0)
            Button(title, action: action)
                .buttonStyle(.bordered)
                .disabled(!library.canEdit)
        }
        .onCard()
    }

    @ViewBuilder
    private var buttons: some View {
        let canUndo = receipt.canUndo && !model.isWorking && library.canEdit
        if isCompact {
            VStack(spacing: Metrics.m) {
                Button(action: done) {
                    Text("Done")
                        .frame(maxWidth: .infinity)
                }
                .buttonStyle(.borderedProminent)
                .controlSize(.large)
                HStack(spacing: Metrics.xl) {
                    if receipt.canUndo {
                        Button("Undo Import", action: confirmUndo)
                            .disabled(!canUndo)
                    }
                    Button("Open So Far", action: openSoFar)
                }
                .textButtonStyle()
                .font(.app(.body))
            }
            .padding(.top, Metrics.s)
        } else {
            HStack(spacing: Metrics.m) {
                if receipt.canUndo {
                    Button("Undo Import", action: confirmUndo)
                        .disabled(!canUndo)
                }
                Button("Open So Far", action: openSoFar)
                Button("Done", action: done)
                    .buttonStyle(.borderedProminent)
                    .keyboardShortcut(.defaultAction)
            }
            .controlSize(.large)
            .padding(.top, Metrics.s)
        }
    }

    /// Closes a sheet; the page starts a new import.
    private func done() {
        if let close {
            close()
        } else {
            model.startOver()
        }
    }

    /// So far, with the import in its money in and out.
    private func openSoFar() { leave { $0.showSoFar() } }

    /// Goes on to another place of the app. A sheet closes first: the place
    /// may open one of its own, which waits until this one is gone.
    private func leave(to place: @escaping @MainActor @Sendable (AppNavigation) -> Void) {
        let navigation = navigation, isSheet = close != nil
        done()
        guard isSheet else { return place(navigation) }
        Task { @MainActor in
            try? await Task.sleep(for: .milliseconds(350))
            place(navigation)
        }
    }
}

/// "Remembered for next time": how each new bank's statements are read
/// and the senders' answers, each with what it applies to on a wide screen.
private struct ImportRememberedCard: View {
    let items: [ImportRemembered]
    @Environment(\.pageLayout) private var layout
    private var isCompact: Bool { !layout.isWide }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            Text("Remembered for next time")
                .font(.app(.subheadline).weight(.semibold))
                .foregroundStyle(Palette.secondaryInk)
                .padding(.horizontal, Metrics.l)
                .padding(.top, Metrics.m)
                .padding(.bottom, Metrics.xs)
                .accessibilityAddTraits(.isHeader)
            ForEach(Array(items.enumerated()), id: \.element.id) { index, item in
                if index > 0 {
                    Divider()
                        .padding(.leading, Metrics.l)
                }
                HStack(alignment: .firstTextBaseline, spacing: Metrics.m) {
                    Image(systemName: "checkmark")
                        .font(.app(.caption).weight(.semibold))
                        .foregroundStyle(Palette.good)
                        .accessibilityHidden(true)
                    Text(item.title)
                        .font(.app(.body))
                        .foregroundStyle(Palette.ink)
                        .frame(maxWidth: .infinity, alignment: .leading)
                    if !isCompact {
                        Text(item.scope)
                            .font(.app(.footnote))
                            .foregroundStyle(Palette.secondaryInk)
                    }
                }
                .padding(.horizontal, Metrics.l)
                .padding(.vertical, Metrics.s + 2)
                .privacySensitiveInFeedback()
            }
        }
        .padding(.bottom, Metrics.xs)
        .cardSurface()
    }
}
